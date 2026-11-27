-- Create lead: the one way a Maybe lead becomes a deal (it needs their name
-- and email, since DripJobs needs an email). A manager checks the
-- details Asmaa read (name, phone, email, address, what they want), fills in
-- what's missing and clicks Create lead. The same person reaching us from
-- another number or email (another Maybe card) joins this one: their
-- conversations merge under one contact. The new deal goes to DripJobs
-- through the company's Zapier hook, when one is saved.

create table if not exists private.dripjobs_hooks (
  org_id uuid primary key references public.organizations(id) on delete cascade,
  hook_secret_id uuid not null,
  updated_at timestamptz not null default now()
);
alter table private.dripjobs_hooks enable row level security;

-- A phone number as +1XXXXXXXXXX (North America) or +digits; null if it isn't one.
create or replace function private.e164(value text)
 returns text
 language sql
 immutable
 set search_path to ''
as $function$
  select case
    when d ~ '^\d{10}$' then '+1' || d
    when d ~ '^1\d{10}$' then '+' || d
    when btrim(value) like '+%' and char_length(d) between 8 and 15 then '+' || d
  end
  from (select regexp_replace(coalesce(value, ''), '\D', '', 'g') as d) x
$function$;

-- Sends a new deal to DripJobs (Zapier), if the company saved a hook.
create or replace function private.dripjobs_send_deal(company uuid, deal uuid)
 returns boolean
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  hook text := (select private.gmail_vault_get(h.hook_secret_id) from private.dripjobs_hooks h where h.org_id = company);
  l public.leads%rowtype;
  c public.contacts%rowtype;
  note text;
begin
  if hook is null then
    return false;
  end if;
  select * into l from public.leads where id = deal and org_id = company;
  select * into c from public.contacts where id = l.contact_id;
  -- DripJobs needs an email for a lead.
  if nullif(btrim(c.email), '') is null then
    return false;
  end if;
  select string_agg(n.body, E'\n\n' order by n.created_at) into note from public.project_notes n where n.project_id = deal;
  perform net.http_post(
    url := hook,
    headers := jsonb_build_object('Content-Type', 'application/json'),
    body := jsonb_build_object(
      'first_name', split_part(btrim(c.name), ' ', 1),
      'last_name', coalesce(nullif(btrim(substr(btrim(c.name), char_length(split_part(btrim(c.name), ' ', 1)) + 1)), ''), '-'),
      'name', btrim(c.name),
      'email', lower(btrim(c.email)),
      'phone', coalesce(c.phone, ''),
      'address', coalesce(l.address, ''),
      'source', coalesce(l.source, 'ServiceFlow'),
      'notes', coalesce(note, ''),
      'serviceflow_deal_id', l.id),
    timeout_milliseconds := 10000);
  return true;
end
$function$;
revoke all on function private.dripjobs_send_deal(uuid, uuid) from public, anon, authenticated;
revoke all on function private.e164(text) from public, anon;

create or replace function public.workflow_create_lead(requested_card uuid, requested_name text, requested_phone text default null,
  requested_email text default null, requested_address text default null, requested_request text default null)
 returns jsonb
 language plpgsql
 security definer
 set search_path to ''
as $function$
#variable_conflict use_variable
declare
  company uuid := public.booking_staff_org();
  card public.workflow_cards%rowtype;
  other public.workflow_cards%rowtype;
  clean_name text := left(nullif(btrim(requested_name), ''), 160);
  phone text := private.e164(requested_phone);
  email text := lower(nullif(btrim(requested_email), ''));
  address text := left(nullif(btrim(requested_address), ''), 300);
  handle text;
  customer uuid;
  conversation uuid;
  stray public.conversations%rowtype;
  deal uuid := extensions.gen_random_uuid();
  entry public.pipeline_stages%rowtype;
  joined text[] := '{}';
  sent boolean;
begin
  select * into card from public.workflow_cards where id = requested_card and org_id = company for update;
  if not found then
    raise exception 'That card is gone.' using errcode = 'P0002';
  end if;
  if card.lead_id is not null then
    raise exception 'This card already has a deal.' using errcode = '22023';
  end if;
  if card.stage <> 'maybe' then
    raise exception 'Only a Maybe lead can become a lead.' using errcode = '22023';
  end if;
  if email is not null and email !~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' then
    raise exception 'That email doesn''t look right.' using errcode = '22023';
  end if;
  if nullif(btrim(requested_phone), '') is not null and phone is null then
    raise exception 'That phone number doesn''t look right.' using errcode = '22023';
  end if;
  -- The card's own number or email counts too.
  select cv.handle, cv.contact_id into handle, customer from public.conversations cv where cv.id = card.conversation_id;
  if handle like '%@%' then
    email := coalesce(email, lower(handle));
  elsif handle is not null then
    phone := coalesce(phone, private.e164(handle));
  end if;
  -- For now a deal needs an email: DripJobs can't take a lead without one.
  if clean_name is null or email is null then
    raise exception 'A lead needs their name and email.' using errcode = '22023';
  end if;

  perform set_config('serviceflow.org_id', company::text, true);
  -- Someone we already know by this phone or email.
  if customer is null then
    select c.id into customer from public.contacts c
    where c.org_id = company and c.kind = 'customer'
      and ((phone is not null and right(coalesce(nullif(c.normalized_phone, ''), regexp_replace(coalesce(c.phone, ''), '\D', '', 'g')), 10) = right(phone, 10))
        or (email is not null and (c.normalized_email = email or lower(btrim(c.email)) = email)))
    order by c.updated_at desc limit 1;
  end if;
  if customer is null then
    customer := extensions.gen_random_uuid();
    insert into public.contacts (id, kind, name, email, phone, normalized_email, normalized_phone, metadata, org_id)
    values (customer, 'customer', clean_name, email, phone, email, regexp_replace(coalesce(phone, ''), '\D', '', 'g'),
      jsonb_build_object('source', 'appointment_workflows'), company);
  else
    perform private.workflow_fill_contact(company, customer, null, clean_name, null, email, phone);
  end if;

  -- Their other Maybe cards (the same person from another number or email) join this one.
  for other in
    select w.* from public.workflow_cards w join public.conversations cv on cv.id = w.conversation_id
    where w.org_id = company and w.id <> card.id and w.lead_id is null and cv.contact_id is null
      and ((phone is not null and cv.handle not like '%@%' and right(regexp_replace(cv.handle, '\D', '', 'g'), 10) = right(phone, 10))
        or (email is not null and lower(cv.handle) = email))
  loop
    update public.workflow_trail set card_id = card.id where card_id = other.id;
    update public.workflow_cards set labels = (
        select coalesce(jsonb_agg(l), '[]'::jsonb) from (
          select distinct on (l ->> 'key') l from jsonb_array_elements(card.labels || other.labels) l
          where l ->> 'key' not in ('reply_ready', 'ready_to_book')) x),
      activity_at = greatest(card.activity_at, other.activity_at)
    where id = card.id returning * into card;
    joined := joined || (select cv.handle from public.conversations cv where cv.id = other.conversation_id);
    delete from public.workflow_cards where id = other.id;
  end loop;

  -- One conversation for them: every number and email they used.
  conversation := private.conversation_for(company, customer, null);
  for stray in
    select * from public.conversations cv
    where cv.org_id = company and cv.contact_id is null
      and (cv.id = card.conversation_id
        or (phone is not null and cv.handle not like '%@%' and right(regexp_replace(cv.handle, '\D', '', 'g'), 10) = right(phone, 10))
        or (email is not null and lower(cv.handle) = email))
  loop
    if stray.id = card.conversation_id then
      update public.workflow_cards set conversation_id = null where id = card.id;
    end if;
    perform private.conversation_for(company, customer, stray.handle);
  end loop;
  update public.conversations set name = null where id = conversation;

  -- The deal (it joins this card: workflow_lead_arrived skips it).
  perform set_config('serviceflow.workflow_card', card.id::text, true);
  select * into entry from public.pipeline_stages
  where org_id = company and pipeline = 'sales' and not is_closed
  order by position limit 1;
  insert into public.leads (id, contact_id, status, source, address, created_at, captured_at, metadata, org_id)
  values (deal, customer, coalesce(entry.record_status, 'new'),
    case card.kind when 'email' then 'Email' when 'text' then 'Text message' else 'Phone Call' end,
    address, now(), now(), jsonb_build_object('created_by', 'create_lead', 'by', auth.uid()), company);
  if entry.id is not null then
    insert into public.pipeline_placements (record_id, org_id, stage_id, moved_by)
    values (deal, company, entry.id, auth.uid());
  end if;
  if nullif(btrim(requested_request), '') is not null then
    insert into public.project_notes (org_id, project_id, body, created_by)
    values (company, deal, left(btrim(requested_request), 4000), auth.uid());
  end if;
  update public.conversation_messages set record_id = deal where conversation_id = conversation and record_id is null;
  update public.outbound_messages set contact_id = customer, record_id = coalesce(record_id, deal), to_override = null
  where conversation_id = conversation and contact_id is null;

  -- The card carries on as their lead.
  update public.workflow_cards set lead_id = deal, updated_at = now(),
    conversation_id = case when exists (select 1 from public.workflow_cards x where x.conversation_id = conversation and x.id <> card.id)
      then null else conversation end
  where id = card.id;
  perform set_config('serviceflow.workflow_card', '', true);
  perform private.workflow_apply(card.id, 'manager', 'confirmed_lead',
    'Created the lead: Warm leads' || case when cardinality(joined) > 0 then ' (joined with ' || array_to_string(joined, ', ') || ')' else '' end,
    'manager', move_to => 'warm', next_read => 'lead_replies', discard => true, actor_kind => 'manager');
  sent := private.dripjobs_send_deal(company, deal);
  return jsonb_build_object('cardId', card.id, 'leadId', deal, 'joined', to_jsonb(joined), 'dripjobs', sent);
end
$function$;
revoke all on function public.workflow_create_lead(uuid, text, text, text, text, text) from public, anon;
grant execute on function public.workflow_create_lead(uuid, text, text, text, text, text) to authenticated;

-- "It's a lead" is now Create lead; the old shortcut is retired.
revoke all on function public.workflow_confirm_lead(uuid, text, text, text, text, text) from authenticated;

-- Booking needs a deal first: Create lead makes it.
do $patch$
declare
  body text;
  old_text text;
begin
  body := pg_get_functiondef('public.workflow_book(uuid,uuid,timestamptz,text,text,text,text,text)'::regprocedure);
  old_text := '  card := private.workflow_lead(company, card, requested_name, requested_address, requested_email, requested_request, true, requested_phone);';
  if position(old_text in body) = 0 then raise exception 'workflow_book changed'; end if;
  body := replace(body, old_text, '  if card.lead_id is null then
    raise exception ''Create the lead first.'' using errcode = ''22023'';
  end if;
' || old_text);
  execute body;
end
$patch$;
