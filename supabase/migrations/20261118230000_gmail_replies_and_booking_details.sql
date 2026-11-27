-- Email works like texting, and a booking has everything it needs.
--
-- 1. The Google app's secret and the mailbox's token live in Vault
--    (encrypted), not in a plain column.
-- 2. Customer emails go out through the company's Gmail when it's connected:
--    a reply joins the customer's email thread. Without Gmail, the email
--    relay sends them as before.
-- 3. Asmaa's reply goes the way they wrote: an email back to an email, a text
--    back to a text. The card can switch it.
-- 4. An email we send from Gmail counts like a text from Quo: waiting on them.
-- 5. Someone without a deal is always a Maybe lead. A deal is made once we
--    have their name (and a phone number or email, which their conversation
--    gives); then the card moves to Warm leads.
-- 6. Booking an estimate also needs the address.
-- 7. A phone number, email or name she reads in their messages fills the
--    blanks on their contact (never overwrites).

-- ─── 1. Gmail secrets in Vault ─────────────────────────────────────────────

alter table private.gmail_connections
  add column if not exists client_secret_id uuid,
  add column if not exists refresh_token_id uuid;

-- Stores a value in Vault (replacing the one at `existing`); null keeps it.
create or replace function private.gmail_vault_put(existing uuid, value text, label text)
 returns uuid
 language plpgsql
 security definer
 set search_path to ''
as $function$
begin
  if nullif(btrim(coalesce(value, '')), '') is null then
    return existing;
  end if;
  if existing is not null and exists (select 1 from vault.secrets where id = existing) then
    perform vault.update_secret(existing, value);
    return existing;
  end if;
  return vault.create_secret(value, label || '_' || extensions.gen_random_uuid()::text, 'ServiceFlow Gmail');
end
$function$;

create or replace function private.gmail_vault_get(secret_id uuid)
 returns text
 language sql
 stable security definer
 set search_path to ''
as $function$
  select d.decrypted_secret from vault.decrypted_secrets d where d.id = $1
$function$;

revoke all on function private.gmail_vault_put(uuid, text, text) from public, anon, authenticated;
revoke all on function private.gmail_vault_get(uuid) from public, anon, authenticated;

update private.gmail_connections set
  client_secret_id = private.gmail_vault_put(client_secret_id, client_secret, 'gmail_client_secret'),
  refresh_token_id = private.gmail_vault_put(refresh_token_id, refresh_token, 'gmail_refresh_token');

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
    'hasSecret', g.client_secret_id is not null,
    'email', g.email,
    'connected', g.refresh_token_id is not null,
    'status', coalesce(g.status, 'setup'),
    'lastError', g.last_error,
    'connectedAt', g.connected_at,
    'syncedAt', g.synced_at,
    'backfillDone', coalesce(g.backfill_done, false),
    'emails', (select count(*) from public.conversation_messages m where m.org_id = company and m.channel = 'email'
      and m.provider_message_id like 'gmail:%'));
end
$function$;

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
  g private.gmail_connections%rowtype;
  changed boolean;
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can change this.' using errcode = '42501';
  end if;
  if client is null or client !~ '\.apps\.googleusercontent\.com$' then
    raise exception 'Paste the client ID: it ends in .apps.googleusercontent.com' using errcode = '22023';
  end if;
  insert into private.gmail_connections (org_id) values (company) on conflict (org_id) do nothing;
  select * into g from private.gmail_connections where org_id = company for update;
  if secret is null and g.client_secret_id is null then
    raise exception 'Paste the client secret too.' using errcode = '22023';
  end if;
  -- A new app disconnects the mailbox: its token belonged to the old app.
  changed := g.client_id is distinct from client;
  if changed and g.refresh_token_id is not null then
    delete from vault.secrets where id = g.refresh_token_id;
  end if;
  update private.gmail_connections set
    client_id = client,
    client_secret_id = private.gmail_vault_put(client_secret_id, secret, 'gmail_client_secret'),
    refresh_token_id = case when changed then null else refresh_token_id end,
    status = case when changed then 'setup' else status end,
    updated_at = now()
  where org_id = company;
end
$function$;

create or replace function public.gmail_oauth_client(requested_org uuid)
 returns jsonb
 language sql
 stable security definer
 set search_path to ''
as $function$
  select jsonb_build_object('clientId', g.client_id, 'clientSecret', private.gmail_vault_get(g.client_secret_id))
  from private.gmail_connections g where g.org_id = requested_org and g.client_id is not null and g.client_secret_id is not null
$function$;
revoke all on function public.gmail_oauth_client(uuid) from public, anon, authenticated;
grant execute on function public.gmail_oauth_client(uuid) to service_role;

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
    refresh_token_id = private.gmail_vault_put(refresh_token_id, requested_refresh_token, 'gmail_refresh_token'),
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

create or replace function public.disconnect_gmail()
 returns void
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
  token uuid;
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can change this.' using errcode = '42501';
  end if;
  select refresh_token_id into token from private.gmail_connections where org_id = company;
  update private.gmail_connections set refresh_token_id = null, status = 'setup', last_error = null, updated_at = now()
  where org_id = company;
  if token is not null then
    delete from vault.secrets where id = token;
  end if;
end
$function$;

create or replace function public.gmail_sync_targets()
 returns jsonb
 language sql
 stable security definer
 set search_path to ''
as $function$
  select coalesce(jsonb_agg(jsonb_build_object(
    'orgId', g.org_id, 'email', g.email, 'clientId', g.client_id, 'clientSecret', private.gmail_vault_get(g.client_secret_id),
    'refreshToken', private.gmail_vault_get(g.refresh_token_id), 'historyId', g.history_id, 'backfillPage', g.backfill_page,
    'backfillDone', g.backfill_done)), '[]'::jsonb)
  from private.gmail_connections g
  where g.refresh_token_id is not null and g.client_id is not null and g.client_secret_id is not null and g.status <> 'error'
$function$;
revoke all on function public.gmail_sync_targets() from public, anon, authenticated;
grant execute on function public.gmail_sync_targets() to service_role;

do $$
begin
  if exists (select 1 from private.gmail_connections
      where (client_secret is not null and private.gmail_vault_get(client_secret_id) is distinct from client_secret)
        or (refresh_token is not null and private.gmail_vault_get(refresh_token_id) is distinct from refresh_token)) then
    raise exception 'Gmail secrets did not move to Vault';
  end if;
end
$$;
alter table private.gmail_connections drop column client_secret, drop column refresh_token;

-- ─── 2. Customer emails through Gmail ──────────────────────────────────────

create or replace function public.claim_outbound_messages(batch_size integer default 50)
 returns jsonb
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  result jsonb;
begin
  update public.outbound_messages m set status = 'skipped', error = r.reason
  from (
    select q.id, coalesce(private.opt_out_reason(q), case
      when nullif(btrim(coalesce(q.to_override, case q.channel when 'email' then c.email else c.phone end)), '') is null
        then case q.channel when 'email' then 'Customer has no email address.' else 'Customer has no mobile number.' end
      end) as reason
    from public.outbound_messages q
    left join public.contacts c on c.id = q.contact_id
    where q.status = 'queued' and q.scheduled_for <= now()
  ) r
  where m.id = r.id and r.reason is not null;

  with due as (
    select id from public.outbound_messages
    where (status = 'queued' and scheduled_for <= now())
      or (status = 'sending' and lease_until < now())
    order by scheduled_for
    limit greatest(1, least(batch_size, 200))
    for update skip locked
  ), claimed as (
    update public.outbound_messages m set status = 'sending', lease_until = now() + interval '5 minutes'
    from due where m.id = due.id
    returning m.*
  )
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', m.id, 'channel', m.channel, 'kind', private.message_kind(m::public.outbound_messages),
      'to', btrim(coalesce(m.to_override, case when m.channel = 'email' then c.email else c.phone end)),
      'subject', private.fill_placeholders(m.subject, c.name, o.name, o.phone),
      'body', private.fill_placeholders(m.body, c.name, o.name, o.phone),
      'attachments', m.attachments,
      'proposalToken', (
        select q.public_token from public.quotes q
        where q.lead_id = coalesce(
            (select id from public.leads where id = m.record_id),
            (select lead_id from public.jobs where id = m.record_id))
          and q.status in ('sent', 'accepted') and q.public_token is not null
        order by q.sent_at desc nulls last limit 1),
      'documentPath', case m.document_kind
        when 'proposal' then (select '/p/' || public_token from public.quotes where id = m.document_id)
        when 'change_order' then (select '/co/' || public_token from public.change_orders where id = m.document_id)
        when 'invoice' then (select '/i/' || public_token from public.invoices where id = m.document_id)
      end,
      -- An email reply threads under the customer's latest email.
      'inReplyTo', case when m.channel = 'email' and m.conversation_id is not null then (
        select coalesce(cm.email_message_id, cm.provider_message_id) from public.conversation_messages cm
        where cm.conversation_id = m.conversation_id and cm.channel = 'email' and cm.direction = 'inbound'
          and (cm.email_message_id is not null or cm.provider_message_id like '<%>')
        order by cm.received_at desc limit 1) end,
      -- The Gmail thread a reply joins: the conversation's latest synced email.
      'thread', case when m.channel = 'email' and m.conversation_id is not null then (
        select jsonb_build_object('threadId', cm.email_thread_id, 'messageId', cm.email_message_id, 'subject', cm.subject)
        from public.conversation_messages cm
        where cm.conversation_id = m.conversation_id and cm.channel = 'email' and cm.email_thread_id is not null
        order by cm.received_at desc limit 1) end,
      -- The company's Gmail, when connected: email goes out from it.
      'gmail', case when m.channel = 'email' then (
        select jsonb_build_object('email', g.email, 'clientId', g.client_id,
          'clientSecret', private.gmail_vault_get(g.client_secret_id), 'refreshToken', private.gmail_vault_get(g.refresh_token_id))
        from private.gmail_connections g
        where g.org_id = m.org_id and g.status = 'connected' and g.email is not null
          and g.client_secret_id is not null and g.refresh_token_id is not null) end,
      'companyName', o.name,
      'replyTo', s.reply_to_email,
      'quoApiKey', s.quo_api_key,
      'quoFrom', s.quo_from_number)), '[]'::jsonb)
  into result
  from claimed m
  left join public.contacts c on c.id = m.contact_id
  join public.organizations o on o.id = m.org_id
  left join private.org_messaging s on s.org_id = m.org_id;
  return result;
end
$function$;
revoke all on function public.claim_outbound_messages(integer) from public, anon, authenticated;
grant execute on function public.claim_outbound_messages(integer) to service_role;

-- ─── 3. Replying the way they wrote ────────────────────────────────────────

-- The card's customer: its deal's contact, or its conversation's.
create or replace function private.workflow_person(card public.workflow_cards)
 returns uuid
 language sql
 stable security definer
 set search_path to ''
as $function$
  select coalesce(
    (select l.contact_id from public.leads l where l.id = card.lead_id),
    (select cv.contact_id from public.conversations cv where cv.id = card.conversation_id))
$function$;

-- Email back to an email, a text back to a text; whichever they can get otherwise.
create or replace function private.workflow_reply_channel(card public.workflow_cards)
 returns text
 language plpgsql
 stable security definer
 set search_path to ''
as $function$
declare
  person uuid := private.workflow_person(card);
  handle text := (select cv.handle from public.conversations cv where cv.id = card.conversation_id);
  phone text;
  email text;
  last_in text;
begin
  select nullif(btrim(c.phone), ''), nullif(btrim(c.email), '') into phone, email from public.contacts c where c.id = person;
  if handle like '%@%' then
    email := coalesce(email, handle);
  elsif handle is not null then
    phone := coalesce(phone, handle);
  end if;
  select cm.channel into last_in from public.conversation_messages cm
  where cm.conversation_id = any(private.workflow_conversations(card)) and cm.direction = 'inbound' and cm.channel in ('sms', 'email')
  order by cm.received_at desc limit 1;
  return case
    when last_in = 'email' and email is not null then 'email'
    when phone is not null then 'sms'
    when email is not null then 'email'
    else 'sms' end;
end
$function$;

-- Asmaa's (approved) reply as an email, in their email thread.
create or replace function private.workflow_send_email(company uuid, card public.workflow_cards, requested_body text)
 returns jsonb
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  person uuid := private.workflow_person(card);
  address text;
  conversation uuid;
  topic text;
  message_id uuid := extensions.gen_random_uuid();
begin
  if nullif(btrim(requested_body), '') is null or char_length(requested_body) > 5000 then
    raise exception 'Write an email of up to 5000 characters.' using errcode = '22023';
  end if;
  address := coalesce(
    (select nullif(btrim(c.email), '') from public.contacts c where c.id = person),
    (select cv.handle from public.conversations cv where cv.id = card.conversation_id and cv.handle like '%@%'));
  if address is null then
    raise exception 'They have no email address: send a text instead.' using errcode = '22023';
  end if;
  if person is not null and exists (select 1 from public.message_opt_outs o where o.contact_id = person and o.channel = 'email') then
    raise exception 'They opted out of email: send a text instead.' using errcode = '42501';
  end if;
  -- The conversation their last email is in, so the reply joins that thread.
  select cm.conversation_id, cm.subject into conversation, topic from public.conversation_messages cm
  where cm.conversation_id = any(private.workflow_conversations(card)) and cm.channel = 'email'
  order by (cm.subject is not null) desc, cm.received_at desc limit 1;
  if conversation is null then
    conversation := case when person is not null then private.conversation_for(company, person, null) else card.conversation_id end;
  end if;
  topic := case when topic is null then 'Your painting project with ' || (select o.name from public.organizations o where o.id = company)
    else 'Re: ' || regexp_replace(topic, '^((re|fwd?)\s*:\s*)+', '', 'i') end;
  perform private.set_acting_org(company);
  insert into public.outbound_messages (id, org_id, record_id, contact_id, conversation_id, channel, subject, body, to_override,
    created_by, sent_by_agent)
  values (message_id, company, card.lead_id, person, conversation, 'email', left(topic, 300), btrim(requested_body),
    case when person is null then address end, null, true);
  if conversation is not null then
    perform private.touch_conversation(conversation, 'email', 'outbound',
      private.message_preview(requested_body, topic, false), now(), false);
  end if;
  update public.leads set status = 'contacted', updated_at = now() where id = card.lead_id and status = 'new';
  return jsonb_build_object('messageId', message_id, 'status', 'queued');
end
$function$;

revoke all on function private.workflow_person(public.workflow_cards) from public, anon, authenticated;
revoke all on function private.workflow_reply_channel(public.workflow_cards) from public, anon, authenticated;
revoke all on function private.workflow_send_email(uuid, public.workflow_cards, text) from public, anon, authenticated;

-- ─── 5–7. Deals, contact details, booking ──────────────────────────────────

-- Fills their contact's blanks (and the deal's address); never overwrites.
create or replace function private.workflow_fill_contact(company uuid, person uuid, deal uuid, requested_name text,
  requested_address text, requested_email text, requested_phone text)
 returns void
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  clean_name text := left(nullif(btrim(requested_name), ''), 160);
  clean_email text := lower(nullif(btrim(requested_email), ''));
  clean_phone text := nullif(btrim(requested_phone), '');
  clean_address text := left(nullif(btrim(requested_address), ''), 300);
begin
  if clean_email is not null and clean_email !~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' then
    clean_email := null;
  end if;
  if clean_phone is not null and char_length(regexp_replace(clean_phone, '\D', '', 'g')) not between 10 and 15 then
    clean_phone := null;
  end if;
  if person is not null and (clean_name is not null or clean_email is not null or clean_phone is not null) then
    perform set_config('serviceflow.org_id', company::text, true);
    update public.contacts c set
      name = case when nullif(btrim(c.name), '') is null or c.name ~ '^[+0-9 ()-]+$' or c.name like '%@%'
        then coalesce(clean_name, c.name) else c.name end,
      email = coalesce(nullif(btrim(c.email), ''), clean_email),
      normalized_email = case when nullif(btrim(c.email), '') is null and clean_email is not null then clean_email else c.normalized_email end,
      phone = coalesce(nullif(btrim(c.phone), ''), clean_phone),
      normalized_phone = case when nullif(btrim(c.phone), '') is null and clean_phone is not null
        then regexp_replace(clean_phone, '\D', '', 'g') else c.normalized_phone end,
      updated_at = now()
    where c.id = person and c.org_id = company
      and ((clean_name is not null and (nullif(btrim(c.name), '') is null or c.name ~ '^[+0-9 ()-]+$' or c.name like '%@%'))
        or (clean_email is not null and nullif(btrim(c.email), '') is null)
        or (clean_phone is not null and nullif(btrim(c.phone), '') is null));
  end if;
  if deal is not null and clean_address is not null then
    update public.leads set address = clean_address, updated_at = now()
    where id = deal and org_id = company and nullif(btrim(address), '') is null;
  end if;
end
$function$;
revoke all on function private.workflow_fill_contact(uuid, uuid, uuid, text, text, text, text) from public, anon, authenticated;

-- Someone who only emailed: a contact (their email) and a deal.
create or replace function private.workflow_email_lead(company uuid, requested_conversation uuid, address text, requested_name text,
  requested_address text, requested_phone text, requested_request text)
 returns uuid
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  mailbox text := lower(btrim(address));
  customer uuid;
  deal uuid := extensions.gen_random_uuid();
  entry public.pipeline_stages%rowtype;
  linked uuid;
  clean_phone text := nullif(btrim(requested_phone), '');
begin
  if clean_phone is not null and char_length(regexp_replace(clean_phone, '\D', '', 'g')) not between 10 and 15 then
    clean_phone := null;
  end if;
  perform set_config('serviceflow.org_id', company::text, true);
  select c.id into customer from public.contacts c
  where c.org_id = company and c.kind = 'customer' and (c.normalized_email = mailbox or lower(btrim(c.email)) = mailbox)
  order by c.updated_at desc limit 1;
  if customer is null then
    customer := extensions.gen_random_uuid();
    insert into public.contacts (id, kind, name, email, phone, normalized_email, normalized_phone, metadata, org_id)
    values (customer, 'customer', left(btrim(requested_name), 160), mailbox, clean_phone, mailbox,
      nullif(regexp_replace(coalesce(clean_phone, ''), '\D', '', 'g'), ''), jsonb_build_object('source', 'email'), company);
  end if;
  select * into entry from public.pipeline_stages
  where org_id = company and pipeline = 'sales' and not is_closed
  order by position limit 1;
  insert into public.leads (id, contact_id, status, source, address, created_at, captured_at, metadata, org_id)
  values (deal, customer, coalesce(entry.record_status, 'new'), 'Email', left(nullif(btrim(requested_address), ''), 300),
    now(), now(), jsonb_build_object('created_by', 'appointment_workflows'), company);
  if entry.id is not null then
    insert into public.pipeline_placements (record_id, org_id, stage_id, moved_by)
    values (deal, company, entry.id, auth.uid());
  end if;
  if nullif(btrim(requested_request), '') is not null then
    insert into public.project_notes (org_id, project_id, body, created_by)
    values (company, deal, left(btrim(requested_request), 4000), auth.uid());
  end if;
  -- Their emails so far move onto the customer.
  linked := private.conversation_for(company, customer, mailbox);
  update public.conversation_messages set record_id = deal where conversation_id = linked and record_id is null;
  update public.outbound_messages set contact_id = customer, record_id = coalesce(record_id, deal), to_override = null
  where conversation_id = linked and contact_id is null;
  return deal;
end
$function$;
revoke all on function private.workflow_email_lead(uuid, uuid, text, text, text, text, text) from public, anon, authenticated;

-- The card's deal. Without a contact, a deal needs their name (their
-- conversation gives a phone number or email); a booking also needs the
-- address. Their phone and email fill the contact.
drop function private.workflow_lead(uuid, public.workflow_cards, text, text, text, text, boolean);
create function private.workflow_lead(company uuid, card public.workflow_cards, requested_name text, requested_address text,
  requested_email text, requested_request text, required boolean, requested_phone text default null)
 returns public.workflow_cards
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  customer uuid := (select cv.contact_id from public.conversations cv where cv.id = card.conversation_id);
  handle text := (select cv.handle from public.conversations cv where cv.id = card.conversation_id);
  clean_name text := nullif(btrim(requested_name), '');
  clean_address text := nullif(btrim(requested_address), '');
  deal uuid;
  other public.workflow_cards%rowtype;
begin
  if card.lead_id is not null then
    perform private.workflow_fill_contact(company, (select l.contact_id from public.leads l where l.id = card.lead_id), card.lead_id,
      requested_name, requested_address, requested_email, requested_phone);
    return card;
  end if;
  -- The deal made here joins this card itself (workflow_lead_arrived skips it).
  perform set_config('serviceflow.workflow_card', card.id::text, true);
  if customer is not null then
    select l.id into deal from public.leads l
    where l.contact_id = customer and l.org_id = company and l.status in ('new', 'contacted', 'estimate_scheduled')
      and not exists (select 1 from public.workflow_cards w where w.lead_id = l.id and w.id <> card.id
        and w.stage in ('booked', 'proposal_sent', 'job_won', 'closed'))
    order by l.created_at desc limit 1;
    if deal is null then
      deal := private.workflow_new_deal(company, customer, requested_address, requested_request);
    end if;
  else
    if clean_name is null or (required and clean_address is null) then
      perform set_config('serviceflow.workflow_card', '', true);
      if required then
        raise exception 'Add their name and address first.' using errcode = '22023';
      end if;
      -- Kept for when the deal is made.
      update public.conversations set name = coalesce(nullif(btrim(name), ''), left(clean_name, 160))
      where id = card.conversation_id and clean_name is not null;
      return card;
    end if;
    if handle like '%@%' then
      deal := private.workflow_email_lead(company, card.conversation_id, handle, clean_name, clean_address, requested_phone, requested_request);
    else
      deal := (public.agent_create_lead(company, card.conversation_id, clean_name, clean_address,
        requested_email, requested_request) ->> 'leadId')::uuid;
    end if;
  end if;
  perform set_config('serviceflow.workflow_card', '', true);
  perform private.workflow_fill_contact(company, (select l.contact_id from public.leads l where l.id = deal), deal,
    requested_name, requested_address, requested_email, requested_phone);
  select * into other from public.workflow_cards where lead_id = deal and id <> card.id;
  if found then
    if other.stage in ('booked', 'proposal_sent', 'job_won', 'closed') then
      update public.workflow_cards w set conversation_id = coalesce(w.conversation_id, (
          select cv.id from public.conversations cv
          where cv.org_id = company and cv.contact_id = (select l.contact_id from public.leads l where l.id = deal)
            and not exists (select 1 from public.workflow_cards x where x.conversation_id = cv.id)
          limit 1)), updated_at = now()
      where w.id = card.id returning * into card;
      return card;
    end if;
    delete from public.workflow_cards where id = card.id;
    update public.workflow_cards set conversation_id = coalesce(conversation_id, card.conversation_id), updated_at = now()
    where id = other.id returning * into other;
    perform private.workflow_trace(company, other.id, card.conversation_id, null, 'manager', 'merged',
      'Joined with the card that already had this deal');
    return other;
  end if;
  update public.workflow_cards set lead_id = deal, updated_at = now() where id = card.id returning * into card;
  return card;
end
$function$;
revoke all on function private.workflow_lead(uuid, public.workflow_cards, text, text, text, text, boolean, text) from public, anon, authenticated;

-- A Maybe lead that now has a deal moves to Warm leads.
create or replace function private.workflow_deal_made(card public.workflow_cards)
 returns public.workflow_cards
 language plpgsql
 security definer
 set search_path to ''
as $function$
begin
  if card.stage = 'maybe' and card.lead_id is not null then
    return private.workflow_apply(card.id, 'rule_sort', 'deal_made', 'We have their name: a deal, Warm leads', null,
      move_to => 'warm');
  end if;
  return card;
end
$function$;
revoke all on function private.workflow_deal_made(public.workflow_cards) from public, anon, authenticated;

-- What a booking still needs: their name, a phone number or email, and the address.
create or replace function private.workflow_missing(card public.workflow_cards)
 returns text[]
 language sql
 stable security definer
 set search_path to ''
as $function$
  select array_remove(array[
    case when nullif(btrim(c.name), '') is null or c.name ~ '^[+0-9 ()-]+$' or c.name like '%@%' then 'name' end,
    case when nullif(btrim(c.phone), '') is null and nullif(btrim(c.email), '') is null then 'phone number or email' end,
    case when nullif(btrim(l.address), '') is null then 'address' end], null)
  from public.leads l left join public.contacts c on c.id = l.contact_id
  where l.id = card.lead_id
$function$;
revoke all on function private.workflow_missing(public.workflow_cards) from public, anon, authenticated;

drop function public.workflow_send_text(uuid, text, text, text, text, text, boolean, boolean);
create function public.workflow_send_text(requested_card uuid, requested_body text, requested_name text default null::text,
  requested_address text default null::text, requested_email text default null::text, requested_request text default null::text,
  requested_edited boolean default null, requested_auto boolean default false, requested_phone text default null::text,
  requested_channel text default null::text)
 returns jsonb
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
  card public.workflow_cards%rowtype;
  recommended jsonb;
  sent jsonb;
  on_her_own boolean := coalesce(requested_auto, false);
  channel text;
begin
  select * into card from public.workflow_cards where id = requested_card and org_id = company for update;
  if not found then
    raise exception 'That card is gone.' using errcode = 'P0002';
  end if;
  if card.stage not in ('maybe', 'cold', 'warm') then
    raise exception 'This card is in %: nothing to send from here.', private.workflow_stage_name(card.stage) using errcode = '22023';
  end if;
  if requested_channel is not null and requested_channel not in ('sms', 'email') then
    raise exception 'Send a text or an email.' using errcode = '22023';
  end if;
  recommended := card.suggestion;
  if on_her_own then
    if coalesce(nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'role', '') <> 'service_role' then
      raise exception 'Not allowed.' using errcode = '42501';
    end if;
    if recommended ->> 'action' is distinct from 'text'
      or not coalesce((recommended ->> 'step') = any((select s.auto_steps from private.workflow_settings s where s.org_id = company)), false)
      or exists (select 1 from jsonb_array_elements(card.labels) l where l ->> 'key' = 'needs_attention') then
      raise exception 'This text needs approval.' using errcode = '22023';
    end if;
  end if;
  card := private.workflow_lead(company, card, requested_name, requested_address, requested_email, requested_request, false, requested_phone);
  channel := coalesce(requested_channel, private.workflow_reply_channel(card));
  if channel = 'email' then
    sent := private.workflow_send_email(company, card, requested_body);
  else
    sent := case when card.lead_id is not null
      then public.agent_send_text(company, card.lead_id, requested_body)
      else public.agent_text_inquiry(company, card.conversation_id, requested_body) end;
  end if;
  update public.outbound_messages set created_by = auth.uid() where id = (sent ->> 'messageId')::uuid;
  card := private.workflow_deal_made(card);
  perform private.workflow_apply(card.id, 'manager', 'sent_text',
    case when on_her_own then 'Asmaa sent the ' || case when channel = 'email' then 'email' else 'text' end || ' on her own: waiting on them'
      else 'Sent the ' || case when channel = 'email' then 'email' else 'text' end || ': waiting on them' end, 'manager',
    add_labels => '[{"key": "waiting_on_them"}]'::jsonb, remove_labels => array['follow_up_due', 'needs_attention'],
    next_read => '', discard => true, actor_kind => case when on_her_own then 'asmaa' else 'manager' end,
    more => jsonb_strip_nulls(jsonb_build_object('messageId', sent ->> 'messageId', 'text', left(requested_body, 1000),
      'step', recommended ->> 'step', 'edited', requested_edited, 'auto', on_her_own, 'channel', channel)),
    follow_up => greatest(private.workflow_follow_up_time(company, recommended), private.workflow_next_morning(company)));
  return jsonb_build_object('cardId', card.id, 'channel', channel);
end
$function$;
revoke all on function public.workflow_send_text(uuid, text, text, text, text, text, boolean, boolean, text, text) from public, anon;
grant execute on function public.workflow_send_text(uuid, text, text, text, text, text, boolean, boolean, text, text) to authenticated, service_role;

drop function public.workflow_book(uuid, uuid, timestamptz, text, text, text, text);
create function public.workflow_book(requested_card uuid, requested_person uuid, requested_starts_at timestamp with time zone,
  requested_name text default null::text, requested_address text default null::text, requested_email text default null::text,
  requested_request text default null::text, requested_phone text default null::text)
 returns jsonb
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
  card public.workflow_cards%rowtype;
  booked jsonb;
  missing text[];
  minutes integer := coalesce((select appointment_minutes from private.workflow_settings where org_id = company), 60);
begin
  select * into card from public.workflow_cards where id = requested_card and org_id = company for update;
  if not found then
    raise exception 'That card is gone.' using errcode = 'P0002';
  end if;
  if card.stage not in ('maybe', 'cold', 'warm') then
    raise exception 'This card is in %: it can''t be booked from here.', private.workflow_stage_name(card.stage) using errcode = '22023';
  end if;
  card := private.workflow_lead(company, card, requested_name, requested_address, requested_email, requested_request, true, requested_phone);
  missing := private.workflow_missing(card);
  if cardinality(missing) > 0 then
    raise exception 'Before booking we need their %. Ask them first.', array_to_string(missing, ', ') using errcode = '22023';
  end if;
  -- The manager's line below records the booking (workflow_appointment_booked skips it).
  perform set_config('serviceflow.workflow_booking', 'on', true);
  booked := public.agent_book_estimate(company, card.lead_id, requested_person, requested_starts_at, minutes);
  perform set_config('serviceflow.workflow_booking', '', true);
  update public.appointments set created_by = auth.uid(), notes = 'Booked from Appointment workflows.'
  where id = (booked ->> 'appointmentId')::uuid;
  perform private.workflow_apply(card.id, 'manager', 'booked', 'Booked ' || (booked ->> 'when') || ' with ' || (booked ->> 'with'),
    'manager', move_to => 'booked', actor_kind => 'manager');
  return booked;
end
$function$;
revoke all on function public.workflow_book(uuid, uuid, timestamptz, text, text, text, text, text) from public, anon;
grant execute on function public.workflow_book(uuid, uuid, timestamptz, text, text, text, text, text) to authenticated, service_role;

drop function public.workflow_confirm_lead(uuid, text, text, text, text);
create function public.workflow_confirm_lead(requested_card uuid, requested_name text default null, requested_address text default null,
  requested_email text default null, requested_request text default null, requested_phone text default null)
 returns jsonb
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
  card public.workflow_cards%rowtype;
begin
  select * into card from public.workflow_cards where id = requested_card and org_id = company for update;
  if not found then
    raise exception 'That card is gone.' using errcode = 'P0002';
  end if;
  if card.stage <> 'maybe' then
    raise exception 'Only a maybe lead can be confirmed.' using errcode = '22023';
  end if;
  -- No deal, no Warm leads: a deal needs their name.
  card := private.workflow_lead(company, card, requested_name, requested_address, requested_email, requested_request, false, requested_phone);
  if card.lead_id is null then
    raise exception 'Add their name first: a deal needs it.' using errcode = '22023';
  end if;
  perform private.workflow_apply(card.id, 'manager', 'confirmed_lead', 'Confirmed a lead: Warm leads', 'manager',
    move_to => 'warm', next_read => 'lead_replies', discard => true, actor_kind => 'manager');
  return jsonb_build_object('cardId', card.id);
end
$function$;
revoke all on function public.workflow_confirm_lead(uuid, text, text, text, text, text) from public, anon;
grant execute on function public.workflow_confirm_lead(uuid, text, text, text, text, text) to authenticated, service_role;

-- ─── Patches to the rules (the text they replace must be there) ────────────

do $patch$
declare
  body text;
  old_text text;
  new_text text;
begin
  -- 4. Our email from Gmail: waiting on them, like a text from Quo.
  body := pg_get_functiondef('private.workflow_message_arrived()'::regprocedure);
  old_text := '    if new.channel = ''email'' then
      return null;
    end if;
    -- A call counts once';
  if position(old_text in body) = 0 then raise exception 'workflow_message_arrived changed (email)'; end if;
  body := replace(body, old_text, '    -- A call counts once');
  old_text := 'signal_kind := case when new.channel = ''sms'' then ''text_out'' when answered';
  if position(old_text in body) = 0 then raise exception 'workflow_message_arrived changed (signal)'; end if;
  body := replace(body, old_text, 'signal_kind := case when new.channel = ''sms'' then ''text_out'' when new.channel = ''email'' then ''email_out'' when answered');
  old_text := 'case when new.channel = ''sms'' then ''texted'' else ''no_answer'' end,
        case when new.channel = ''sms'' then ''We texted them from Quo: waiting on them''';
  if position(old_text in body) = 0 then raise exception 'workflow_message_arrived changed (texted)'; end if;
  body := replace(body, old_text, 'case new.channel when ''sms'' then ''texted'' when ''email'' then ''emailed'' else ''no_answer'' end,
        case when new.channel = ''email'' then ''We emailed them from Gmail: waiting on them''
          when new.channel = ''sms'' then ''We texted them from Quo: waiting on them''');
  old_text := 'case when person is null then ''A new number: Maybe lead''';
  if position(old_text in body) = 0 then raise exception 'workflow_message_arrived changed (new number)'; end if;
  body := replace(body, old_text, 'case when person is null and new.channel = ''email'' then ''Someone new emailed: Maybe lead'' when person is null then ''A new number: Maybe lead''');
  execute body;

  -- Our emails (not reminders or drips) answer them too, and count toward the follow-ups.
  body := pg_get_functiondef('private.workflow_unanswered_since(public.workflow_cards)'::regprocedure);
  old_text := 'o.org_id = card.org_id and o.channel = ''sms''';
  if position(old_text in body) = 0 then raise exception 'workflow_unanswered_since changed'; end if;
  body := replace(body, old_text, 'o.org_id = card.org_id and (o.channel = ''sms'' or (o.channel = ''email'' and o.reminder_rule_id is null and o.drip_step_id is null))');
  execute body;
  body := pg_get_functiondef('private.workflow_unanswered(public.workflow_cards)'::regprocedure);
  old_text := 'o.org_id = card.org_id and o.channel = ''sms''';
  if position(old_text in body) = 0 then raise exception 'workflow_unanswered changed'; end if;
  body := replace(body, old_text, 'o.org_id = card.org_id and (o.channel = ''sms'' or (o.channel = ''email'' and o.reminder_rule_id is null and o.drip_step_id is null))');
  execute body;

  -- 5. A lead without a deal stays a Maybe lead; 7. what she read fills their contact.
  body := pg_get_functiondef('public.workflow_save_read(uuid,text,jsonb)'::regprocedure);
  old_text := '      card := private.workflow_lead(company, card, given ->> ''name'', given ->> ''address'', given ->> ''email'', given ->> ''request'', false);
      card := private.workflow_apply(card.id, ''rule_sort'', ''confirmed'', ''A confirmed lead: Warm leads'', null,
        move_to => ''warm'', next_read => ''lead_replies'');';
  if position(old_text in body) = 0 then raise exception 'workflow_save_read changed (sort)'; end if;
  body := replace(body, old_text, '      card := private.workflow_lead(company, card, given ->> ''name'', given ->> ''address'', given ->> ''email'', given ->> ''request'', false,
        given ->> ''phone'');
      if card.lead_id is not null then
        card := private.workflow_apply(card.id, ''rule_sort'', ''confirmed'', ''A confirmed lead with a deal: Warm leads'', null,
          move_to => ''warm'', next_read => ''lead_replies'');
      else
        card := private.workflow_apply(card.id, ''rule_sort'', ''confirmed_no_deal'',
          ''A lead, no deal yet: stays a Maybe lead while Asmaa gets their name'', null, next_read => ''lead_replies'');
      end if;');
  old_text := '  -- A writing step. Her answer first, as she gave it.';
  if position(old_text in body) = 0 then raise exception 'workflow_save_read changed (write)'; end if;
  body := replace(body, old_text, '  -- Their details she read fill the blanks on their contact.
  perform private.workflow_fill_contact(company, private.workflow_person(card), card.lead_id,
    given ->> ''name'', given ->> ''address'', given ->> ''email'', given ->> ''phone'');
  if card.lead_id is null and nullif(btrim(given ->> ''name''), '''') is not null then
    update public.conversations set name = coalesce(nullif(btrim(name), ''''), left(btrim(given ->> ''name''), 160))
    where id = card.conversation_id;
  end if;
' || old_text);
  execute body;
end
$patch$;

-- 5. Open cards without a deal go back to Maybe lead.
do $$
declare
  card public.workflow_cards%rowtype;
begin
  for card in select * from public.workflow_cards where lead_id is null and stage in ('cold', 'warm') loop
    perform private.workflow_apply(card.id, 'rule_sort', 'no_deal', 'No deal yet: back to Maybe lead until we have their name',
      null, move_to => 'maybe', reopen => true);
  end loop;
end
$$;
