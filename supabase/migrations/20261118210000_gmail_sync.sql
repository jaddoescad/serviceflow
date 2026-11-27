-- Gmail: a company's mailbox in its conversations.
--
-- A manager pastes the company's Google app (client ID and secret) in
-- Settings › Messaging › Gmail and connects the mailbox (info@…). The
-- gmail-sync function reads the last 90 days once, then what's new every
-- minute, and stores each email in the customer's conversation next to their
-- texts and calls: matched by email address to a contact, or a new
-- conversation for a real person who isn't one yet (a Maybe lead, like an
-- unknown number). Automated mail (newsletters, notifications) isn't stored
-- for people we don't know. Disconnecting keeps the emails already synced.

create table if not exists private.gmail_connections (
  org_id uuid primary key references public.organizations(id) on delete cascade,
  client_id text,
  client_secret text,
  email text,
  refresh_token text,
  -- Gmail's history cursor: what's new is read from here.
  history_id text,
  -- The first 90-day read, a page at a time.
  backfill_page text,
  backfill_done boolean not null default false,
  status text not null default 'setup' check (status in ('setup', 'connected', 'error')),
  last_error text,
  connected_by uuid,
  connected_at timestamptz,
  synced_at timestamptz,
  updated_at timestamptz not null default now()
);
alter table private.gmail_connections enable row level security;

-- Gmail's thread and the email's Message-ID, to reply in the same thread.
alter table public.conversation_messages
  add column if not exists email_thread_id text,
  add column if not exists email_message_id text;

-- The connection for Settings (managers only); never the secret or token.
create or replace function public.get_gmail_settings()
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
  g private.gmail_connections%rowtype;
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can see this.' using errcode = '42501';
  end if;
  select * into g from private.gmail_connections where org_id = company;
  return jsonb_build_object(
    'clientId', g.client_id,
    'hasSecret', g.client_secret is not null,
    'email', g.email,
    'connected', g.refresh_token is not null,
    'status', coalesce(g.status, 'setup'),
    'lastError', g.last_error,
    'connectedAt', g.connected_at,
    'syncedAt', g.synced_at,
    'backfillDone', coalesce(g.backfill_done, false),
    'emails', (select count(*) from public.conversation_messages m where m.org_id = company and m.channel = 'email'
      and m.provider_message_id like 'gmail:%'));
end
$function$;

-- Save the company's Google app. A blank secret keeps the saved one. A new
-- app disconnects the mailbox: its token belonged to the old app.
create or replace function public.save_gmail_client(requested_client_id text, requested_client_secret text default null)
 returns void
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
  client text := nullif(btrim(coalesce(requested_client_id, '')), '');
  secret text := nullif(btrim(coalesce(requested_client_secret, '')), '');
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can change this.' using errcode = '42501';
  end if;
  if client is null or client !~ '\.apps\.googleusercontent\.com$' then
    raise exception 'Paste the client ID: it ends in .apps.googleusercontent.com' using errcode = '22023';
  end if;
  insert into private.gmail_connections (org_id, client_id, client_secret)
  values (company, client, secret)
  on conflict (org_id) do update set
    client_id = excluded.client_id,
    client_secret = coalesce(excluded.client_secret, private.gmail_connections.client_secret),
    refresh_token = case when private.gmail_connections.client_id is distinct from excluded.client_id then null
      else private.gmail_connections.refresh_token end,
    status = case when private.gmail_connections.client_id is distinct from excluded.client_id then 'setup'
      else private.gmail_connections.status end,
    updated_at = now();
  if (select client_secret from private.gmail_connections where org_id = company) is null then
    raise exception 'Paste the client secret too.' using errcode = '22023';
  end if;
end
$function$;

-- The app, for the connect and callback routes (server side, service role).
create or replace function public.gmail_oauth_client(requested_org uuid)
 returns jsonb
 language sql
 stable security definer
 set search_path to ''
as $function$
  select jsonb_build_object('clientId', g.client_id, 'clientSecret', g.client_secret)
  from private.gmail_connections g where g.org_id = requested_org and g.client_id is not null and g.client_secret is not null
$function$;
revoke all on function public.gmail_oauth_client(uuid) from public, anon, authenticated;
grant execute on function public.gmail_oauth_client(uuid) to service_role;

-- The mailbox, after Google's consent screen (managers only).
create or replace function public.save_gmail_connection(requested_refresh_token text, requested_email text)
 returns void
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
  mailbox text := lower(nullif(btrim(coalesce(requested_email, '')), ''));
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can change this.' using errcode = '42501';
  end if;
  if nullif(btrim(coalesce(requested_refresh_token, '')), '') is null or mailbox is null then
    raise exception 'Google didn''t send the connection back. Try again.' using errcode = '22023';
  end if;
  update private.gmail_connections set
    refresh_token = requested_refresh_token,
    -- Another mailbox starts its own sync.
    history_id = case when email is distinct from mailbox then null else history_id end,
    backfill_page = case when email is distinct from mailbox then null else backfill_page end,
    backfill_done = case when email is distinct from mailbox then false else backfill_done end,
    email = mailbox, status = 'connected', last_error = null,
    connected_by = auth.uid(), connected_at = now(), updated_at = now()
  where org_id = company;
  if not found then
    raise exception 'Save the Google app first.' using errcode = '22023';
  end if;
end
$function$;

-- Stop syncing. The emails already synced stay.
create or replace function public.disconnect_gmail()
 returns void
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can change this.' using errcode = '42501';
  end if;
  update private.gmail_connections set refresh_token = null, status = 'setup', last_error = null, updated_at = now()
  where org_id = company;
end
$function$;

-- Mailboxes to sync (gmail-sync, service role).
create or replace function public.gmail_sync_targets()
 returns jsonb
 language sql
 stable security definer
 set search_path to ''
as $function$
  select coalesce(jsonb_agg(jsonb_build_object(
    'orgId', g.org_id, 'email', g.email, 'clientId', g.client_id, 'clientSecret', g.client_secret,
    'refreshToken', g.refresh_token, 'historyId', g.history_id, 'backfillPage', g.backfill_page,
    'backfillDone', g.backfill_done)), '[]'::jsonb)
  from private.gmail_connections g
  where g.refresh_token is not null and g.client_id is not null and g.client_secret is not null and g.status <> 'error'
$function$;
revoke all on function public.gmail_sync_targets() from public, anon, authenticated;
grant execute on function public.gmail_sync_targets() to service_role;

-- How a run went (gmail-sync, service role). A revoked token stops the sync
-- until a manager connects again; other errors are shown and retried.
create or replace function public.gmail_sync_progress(requested_org uuid, requested_history_id text, requested_backfill_page text,
  requested_backfill_done boolean, requested_error text default null, requested_revoked boolean default false)
 returns void
 language sql
 security definer
 set search_path to ''
as $function$
  update private.gmail_connections set
    history_id = coalesce(requested_history_id, history_id),
    backfill_page = case when requested_backfill_done then null else requested_backfill_page end,
    backfill_done = coalesce(requested_backfill_done, backfill_done),
    status = case when requested_revoked then 'error' else status end,
    last_error = left(requested_error, 500),
    synced_at = case when requested_error is null then now() else synced_at end,
    updated_at = now()
  where org_id = requested_org
$function$;
revoke all on function public.gmail_sync_progress(uuid, text, text, boolean, text, boolean) from public, anon, authenticated;
grant execute on function public.gmail_sync_progress(uuid, text, text, boolean, text, boolean) to service_role;

-- Store emails from Gmail (gmail-sync, service role). Each item:
-- {id, threadId, messageId, from, fromName, to: [], cc: [], subject, body, at, automated}.
-- Returns how many were stored.
create or replace function public.gmail_store(requested_org uuid, requested_messages jsonb)
 returns integer
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  g private.gmail_connections%rowtype;
  ours text;
  our_domain text;
  item jsonb;
  sender text;
  others text[];
  counterparty text;
  direction text;
  person uuid;
  conversation uuid;
  at timestamptz;
  stored integer := 0;
  provider text;
  preview text;
begin
  select * into g from private.gmail_connections where org_id = requested_org;
  if not found or g.email is null then
    return 0;
  end if;
  ours := lower(g.email);
  our_domain := split_part(ours, '@', 2);

  for item in select * from jsonb_array_elements(coalesce(requested_messages, '[]'::jsonb)) loop
    provider := 'gmail:' || (item ->> 'id');
    -- Already here, or sent by ServiceFlow (it keeps its own copy).
    if exists (select 1 from public.conversation_messages m where m.org_id = requested_org and m.channel = 'email'
          and m.provider_message_id = provider)
        or exists (select 1 from public.outbound_messages o where o.org_id = requested_org and o.provider_message_id = provider) then
      continue;
    end if;
    sender := lower(btrim(coalesce(item ->> 'from', '')));
    select coalesce(array_agg(lower(btrim(v))), '{}') into others
    from jsonb_array_elements_text(coalesce(item -> 'to', '[]'::jsonb) || coalesce(item -> 'cc', '[]'::jsonb)) v;
    if sender = ours or split_part(sender, '@', 2) = our_domain then
      direction := 'outbound';
      select a into counterparty from unnest(others) a where split_part(a, '@', 2) <> our_domain and a <> ours limit 1;
    else
      direction := 'inbound';
      counterparty := sender;
    end if;
    if counterparty is null or counterparty !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then
      continue;
    end if;
    -- The team writing to each other isn't a customer conversation.
    if exists (select 1 from public.employees e where lower(e.email) = counterparty) then
      continue;
    end if;
    at := coalesce((item ->> 'at')::timestamptz, now());

    select c.id into person from public.contacts c
    where c.org_id = requested_org and (c.normalized_email = counterparty or lower(btrim(c.email)) = counterparty)
    order by c.updated_at desc nulls last limit 1;
    if person is not null then
      conversation := private.conversation_for(requested_org, person, counterparty);
    else
      select id into conversation from public.conversations
      where org_id = requested_org and contact_id is null and handle = counterparty;
      if conversation is null then
        -- Someone new: only a real person writing to us starts a conversation.
        if direction = 'outbound' or coalesce((item ->> 'automated')::boolean, false) then
          continue;
        end if;
        conversation := private.conversation_for(requested_org, null, counterparty);
        update public.conversations set name = coalesce(name, nullif(btrim(item ->> 'fromName'), ''))
        where id = conversation;
      end if;
    end if;

    insert into public.conversation_messages (org_id, conversation_id, direction, channel, from_address, to_address,
      subject, body, attachments, provider_message_id, received_at, email_thread_id, email_message_id)
    values (requested_org, conversation, direction, 'email', sender, array_to_string(others, ', '),
      nullif(left(btrim(coalesce(item ->> 'subject', '')), 300), ''), left(coalesce(item ->> 'body', ''), 20000), '[]'::jsonb,
      provider, at, item ->> 'threadId', item ->> 'messageId')
    on conflict do nothing;
    if not found then
      continue;
    end if;
    stored := stored + 1;
    preview := private.message_preview(item ->> 'body', item ->> 'subject', false);
    update public.conversations set
      last_message_at = at, last_message_preview = preview, last_message_channel = 'email', last_message_direction = direction,
      -- Old mail from the first read isn't new.
      is_unread = case when direction = 'inbound' and at > now() - interval '2 days' then true
        when direction = 'outbound' then false else is_unread end
    where id = conversation and (last_message_at is null or last_message_at <= at);
  end loop;
  return stored;
end
$function$;
revoke all on function public.gmail_store(uuid, jsonb) from public, anon, authenticated;
grant execute on function public.gmail_store(uuid, jsonb) to service_role;

-- Optional schedule moved to supabase/optional/automation.sql
