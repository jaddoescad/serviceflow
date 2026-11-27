-- Appointment workflows, rebuilt as a blueprint (the Flows tab draws it).
--
-- Columns, left to right: Maybe lead, Cold leads, Warm leads, Booked,
-- Proposal sent, Job won, Closed. The last three follow the card's deal
-- (its proposals, its job, its status in Sales), which is only read here.
-- Cards only move right; the one way back is a closed lead writing again
-- (or a manager reopening it). Labels say what's going on with a card: rules
-- set some, Asmaa others. Every move, label and read is recorded in
-- workflow_trail with the blueprint step and the check that matched, so a
-- card's path can be replayed on the Flows map. Asmaa's prompts live per
-- step, with versions. Numbers on the AI off list never make cards and are
-- never read.
--
-- The step and check ids here match web/src/lib/workflow-flows.ts.

-- ─── Tables ────────────────────────────────────────────────────────────────

alter table public.workflow_cards drop constraint if exists workflow_cards_stage_check;
-- Making a maybe lead's deal merges their conversation into the new
-- customer's (the old one is deleted), so a card briefly has neither until
-- its deal is set: the card then follows the deal.
alter table public.workflow_cards drop constraint if exists workflow_cards_check;
alter table public.workflow_cards
  add column if not exists labels jsonb not null default '[]'::jsonb,
  add column if not exists read_step text,
  add column if not exists closed_at timestamptz;
alter table public.workflow_cards alter column stage set default 'maybe';

-- What happened to each card, in order: the signal, the step and check that
-- placed it, the column move, the labels, who did it. `detail` holds Asmaa's
-- whole read (prompt versions, what she was given, her answer) for 90 days.
create table if not exists public.workflow_trail (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations (id) on delete cascade,
  card_id uuid references public.workflow_cards (id) on delete cascade,
  conversation_id uuid references public.conversations (id) on delete set null,
  at timestamptz not null default clock_timestamp(),
  signal text,
  step text not null,
  check_key text,
  from_stage text,
  to_stage text,
  labels_added text[] not null default '{}',
  labels_removed text[] not null default '{}',
  actor text not null check (actor in ('rule', 'asmaa', 'manager')),
  actor_id uuid references public.employees (id) on delete set null,
  summary text check (char_length(summary) <= 500),
  detail jsonb
);
create index if not exists workflow_trail_card on public.workflow_trail (card_id, at);
create index if not exists workflow_trail_step on public.workflow_trail (org_id, step, at desc);
create index if not exists workflow_trail_conversation on public.workflow_trail (conversation_id, at) where conversation_id is not null;
alter table public.workflow_trail enable row level security;
revoke all on public.workflow_trail from anon, authenticated;

-- The labels a company uses: built-in ones (rules and Asmaa) and its own
-- (Asmaa sets those too, going by their "when" line).
create table if not exists public.workflow_labels (
  org_id uuid not null references public.organizations (id) on delete cascade,
  key text not null check (key ~ '^[a-z][a-z0-9_]{1,40}$'),
  name text not null check (char_length(btrim(name)) between 1 and 40),
  color text not null default 'gray' check (color in ('gray', 'blue', 'green', 'yellow', 'orange', 'red', 'purple')),
  when_text text not null default '' check (char_length(when_text) <= 300),
  set_by text not null check (set_by in ('rule', 'asmaa')),
  builtin boolean not null default false,
  position integer not null default 0,
  updated_at timestamptz not null default now(),
  primary key (org_id, key)
);
alter table public.workflow_labels enable row level security;
revoke all on public.workflow_labels from anon, authenticated;

-- Asmaa's prompts, one per step plus the shared ones, every edit a version.
create table if not exists private.workflow_prompts (
  org_id uuid not null references public.organizations (id) on delete cascade,
  step text not null check (step in ('asmaa', 'voice', 'company_facts', 'times', 'labels',
    'sort', 'first_text', 'maybe_reply', 'lead_replies', 'follow_up', 'after_call')),
  version integer not null check (version >= 1),
  body text not null check (char_length(body) <= 20000),
  created_by uuid references public.employees (id) on delete set null,
  created_at timestamptz not null default now(),
  primary key (org_id, step, version)
);
alter table private.workflow_prompts enable row level security;

-- Messages from customers with work on the go (or an estimate booked): no
-- card, but Asmaa checks whether it's a new project.
create table if not exists private.workflow_sorts (
  conversation_id uuid primary key references public.conversations (id) on delete cascade,
  org_id uuid not null references public.organizations (id) on delete cascade,
  due_at timestamptz not null,
  claimed_at timestamptz
);
alter table private.workflow_sorts enable row level security;

-- "Not customers" becomes the AI off list, with a category.
alter table if exists private.workflow_not_customers rename to workflow_ai_off;
alter table private.workflow_ai_off add column if not exists category text not null default 'other'
  check (category in ('crew', 'subcontractor', 'supplier', 'job_applicant', 'spam', 'other'));
update private.workflow_ai_off set category = 'crew' where reason ilike 'crew%' and category = 'other';

-- ─── Helpers ───────────────────────────────────────────────────────────────

-- Cards are only made for companies that use Appointment workflows.
create or replace function private.workflow_uses(company uuid)
 returns boolean
 language sql
 stable security definer
 set search_path to ''
as $function$
  select exists (select 1 from private.workflow_settings s where s.org_id = company)
$function$;

-- The last 10 digits of a phone number, or null.
create or replace function private.workflow_phone_key(value text)
 returns text
 language sql
 immutable
 set search_path to ''
as $function$
  select case when char_length(regexp_replace(coalesce(value, ''), '\D', '', 'g')) >= 10
    then right(regexp_replace(value, '\D', '', 'g'), 10) end
$function$;

create or replace function private.workflow_ai_off_name(category text)
 returns text
 language sql
 immutable
 set search_path to ''
as $function$
  select case category when 'crew' then 'Crew' when 'subcontractor' then 'Subcontractor' when 'supplier' then 'Supplier'
    when 'job_applicant' then 'Job applicant' when 'spam' then 'Spam' else 'Other' end
$function$;

-- Why Asmaa doesn't read a number: a team member's phone, or the AI off
-- list. Null when she does.
create or replace function private.workflow_ai_off_reason(company uuid, handle text)
 returns text
 language sql
 stable security definer
 set search_path to ''
as $function$
  select case
    when private.workflow_phone_key(handle) is null then null
    when exists (
      select 1 from public.org_members m
      join public.employees e on e.id = m.user_id
      where m.org_id = company and private.workflow_phone_key(e.phone) = private.workflow_phone_key(handle)) then 'Team member'
    else (select private.workflow_ai_off_name(a.category) from private.workflow_ai_off a
      where a.org_id = company and a.phone_key = private.workflow_phone_key(handle)) end
$function$;

-- Kept for older callers.
create or replace function private.workflow_is_team_number(company uuid, handle text)
 returns boolean
 language sql
 stable security definer
 set search_path to ''
as $function$
  select private.workflow_ai_off_reason(company, handle) is not null
$function$;

create or replace function private.workflow_stage_rank(stage text)
 returns integer
 language sql
 immutable
 set search_path to ''
as $function$
  select case stage when 'maybe' then 0 when 'cold' then 1 when 'warm' then 2 when 'booked' then 3
    when 'proposal_sent' then 4 when 'job_won' then 5 when 'closed' then 6 end
$function$;

create or replace function private.workflow_stage_name(stage text)
 returns text
 language sql
 immutable
 set search_path to ''
as $function$
  select case stage when 'maybe' then 'Maybe lead' when 'cold' then 'Cold leads' when 'warm' then 'Warm leads'
    when 'booked' then 'Booked' when 'proposal_sent' then 'Proposal sent' when 'job_won' then 'Job won'
    when 'closed' then 'Closed' else stage end
$function$;

-- How far a deal got in Sales: a job won (accepted proposal, a job, or
-- marked won), a proposal sent, or lost. Null before that.
create or replace function private.workflow_deal_state(deal uuid)
 returns text
 language sql
 stable security definer
 set search_path to ''
as $function$
  select case
    when l.status = 'won'
      or exists (select 1 from public.jobs j where j.lead_id = l.id and j.status <> 'cancelled')
      or exists (select 1 from public.quotes q where q.lead_id = l.id and q.status = 'accepted') then 'job_won'
    when l.status = 'proposal_sent'
      or exists (select 1 from public.quotes q where q.lead_id = l.id and q.status = 'sent') then 'proposal_sent'
    when l.status in ('lost', 'cancelled') then 'lost'
  end
  from public.leads l where l.id = deal
$function$;

-- Where a customer is with us, apart from an open card: work on the go, a
-- proposal out, or a past customer.
create or replace function private.workflow_customer_state(company uuid, person uuid)
 returns text
 language sql
 stable security definer
 set search_path to ''
as $function$
  select case
    when person is null then null
    when exists (select 1 from public.jobs j where j.org_id = company and j.status in ('active', 'scheduled')
      and (j.contact_id = person or j.lead_id in (select l.id from public.leads l where l.contact_id = person))) then 'active_job'
    when exists (select 1 from public.quotes q join public.leads l on l.id = q.lead_id
      where q.org_id = company and l.contact_id = person and q.status = 'sent'
        and coalesce(q.sent_at, q.created_at) > now() - interval '120 days') then 'proposal_out'
    when exists (select 1 from public.leads l where l.org_id = company and l.contact_id = person) then 'past_customer'
  end
$function$;

create or replace function private.workflow_card_name(requested_card uuid)
 returns text
 language sql
 stable security definer
 set search_path to ''
as $function$
  select coalesce(nullif(btrim(c.name), ''), nullif(btrim(cv.name), ''), c.phone, cv.handle, 'Unknown')
  from public.workflow_cards w
  left join public.leads l on l.id = w.lead_id
  left join public.conversations cv on cv.id = w.conversation_id
  left join public.contacts c on c.id = coalesce(l.contact_id, cv.contact_id)
  where w.id = requested_card
$function$;

-- One line of the trail.
create or replace function private.workflow_trace(
  company uuid, card uuid, conversation uuid, signal_kind text, at_step text, matched text, line text,
  moved_from text default null, moved_to text default null,
  added text[] default '{}', removed text[] default '{}',
  actor_kind text default 'rule', more jsonb default null)
 returns uuid
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  made uuid;
begin
  insert into public.workflow_trail (org_id, card_id, conversation_id, signal, step, check_key, summary,
    from_stage, to_stage, labels_added, labels_removed, actor, actor_id, detail)
  values (company, card, conversation, signal_kind, at_step, matched, left(line, 500),
    moved_from, moved_to, coalesce(added, '{}'), coalesce(removed, '{}'), actor_kind,
    case when actor_kind = 'manager' then (select e.id from public.employees e where e.id = auth.uid()) end,
    more)
  returning id into made;
  return made;
end
$function$;

-- The one way a card changes: its column (left to right only, unless
-- reopening), its labels, what Asmaa reads next, its recommendation and
-- follow-up time, recorded as one line of the trail.
create or replace function private.workflow_apply(
  requested_card uuid,
  at_step text,
  matched text,
  line text,
  signal_kind text default null,
  move_to text default null,
  add_labels jsonb default '[]'::jsonb,
  remove_labels text[] default '{}',
  next_read text default null,
  discard boolean default false,
  reopen boolean default false,
  actor_kind text default 'rule',
  more jsonb default null,
  follow_up timestamptz default null,
  clear_follow_up boolean default false,
  seen_at timestamptz default null)
 returns public.workflow_cards
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  card public.workflow_cards%rowtype;
  previous text;
  target text;
  blocked boolean := false;
  dropping text[] := coalesce(remove_labels, '{}');
  kept jsonb;
  item jsonb;
  before_keys text[];
  after_keys text[];
begin
  select * into card from public.workflow_cards where id = requested_card for update;
  if not found then
    return null;
  end if;
  previous := card.stage;
  target := coalesce(move_to, card.stage);
  -- Cards only move left to right. Reopening is the one way back.
  if private.workflow_stage_rank(target) < private.workflow_stage_rank(previous) and not reopen then
    target := previous;
    blocked := true;
  end if;
  if discard or target in ('booked', 'proposal_sent', 'job_won', 'closed') then
    dropping := dropping || array['reply_ready', 'ready_to_book'];
  end if;
  if target in ('booked', 'proposal_sent', 'job_won', 'closed') and target <> previous then
    -- Done for now: only the labels about who they are stay.
    dropping := dropping || coalesce((select array_agg(l ->> 'key') from jsonb_array_elements(card.labels) l
      where l ->> 'key' not in ('returning_customer', 'came_back')), '{}');
  end if;
  if reopen then
    dropping := dropping || coalesce((select array_agg(l ->> 'key') from jsonb_array_elements(card.labels) l
      where l ->> 'key' like 'closed\_%'), '{}');
  end if;
  before_keys := coalesce((select array_agg(l ->> 'key') from jsonb_array_elements(card.labels) l), '{}');
  kept := coalesce((select jsonb_agg(l) from jsonb_array_elements(card.labels) l where not (l ->> 'key' = any(dropping))), '[]'::jsonb);
  for item in select * from jsonb_array_elements(coalesce(add_labels, '[]'::jsonb)) loop
    continue when nullif(item ->> 'key', '') is null;
    kept := coalesce((select jsonb_agg(l) from jsonb_array_elements(kept) l where l ->> 'key' <> item ->> 'key'), '[]'::jsonb)
      || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('key', item ->> 'key',
        'reason', left(nullif(btrim(item ->> 'reason'), ''), 200), 'by', actor_kind, 'at', now())));
  end loop;
  after_keys := coalesce((select array_agg(l ->> 'key') from jsonb_array_elements(kept) l), '{}');

  update public.workflow_cards w set
    stage = target,
    labels = kept,
    suggestion = case when discard or target in ('booked', 'proposal_sent', 'job_won', 'closed') then null else w.suggestion end,
    suggested_at = case when discard or target in ('booked', 'proposal_sent', 'job_won', 'closed') then null else w.suggested_at end,
    read_step = case when target in ('booked', 'proposal_sent', 'job_won', 'closed') then null
      when next_read is null then w.read_step else nullif(next_read, '') end,
    draft_claimed_at = case when nullif(next_read, '') is not null then null else w.draft_claimed_at end,
    follow_up_at = case when clear_follow_up or target in ('booked', 'proposal_sent', 'job_won', 'closed') then null
      else coalesce(follow_up, w.follow_up_at) end,
    closed_at = case when target = 'closed' then coalesce(w.closed_at, now()) end,
    reason = (select left(l ->> 'reason', 500) from jsonb_array_elements(kept) l
      where l ->> 'key' = 'needs_attention' or l ->> 'key' like 'closed\_%' order by l ->> 'at' desc limit 1),
    activity_at = greatest(w.activity_at, coalesce(seen_at, w.activity_at)),
    updated_at = now()
  where w.id = card.id
  returning * into card;

  perform private.workflow_trace(card.org_id, card.id, card.conversation_id, signal_kind, at_step, matched,
    case when blocked then line || '. Stayed in ' || private.workflow_stage_name(previous) || ': cards only move right.' else line end,
    case when target <> previous then previous end, case when target <> previous then target end,
    array(select unnest(after_keys) except select unnest(before_keys)),
    array(select unnest(before_keys) except select unnest(after_keys)),
    actor_kind, more);
  return card;
end
$function$;

-- A new card, recorded as the trail's first line.
create or replace function private.workflow_new_card(
  company uuid, conversation uuid, deal uuid, card_kind text, start_stage text, first_labels jsonb, first_read text,
  at_step text, matched text, line text, signal_kind text, seen_at timestamptz, actor_kind text default 'rule')
 returns uuid
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  made uuid;
begin
  insert into public.workflow_cards (org_id, conversation_id, lead_id, kind, stage, labels, read_step, activity_at)
  values (company, conversation, deal, card_kind, start_stage,
    coalesce((select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('key', l ->> 'key', 'reason', l ->> 'reason', 'by', actor_kind, 'at', now())))
      from jsonb_array_elements(coalesce(first_labels, '[]'::jsonb)) l), '[]'::jsonb),
    first_read, coalesce(seen_at, now()))
  on conflict do nothing
  returning id into made;
  if made is not null then
    perform private.workflow_trace(company, made, conversation, signal_kind, at_step, matched, line, null, start_stage,
      coalesce((select array_agg(l ->> 'key') from jsonb_array_elements(coalesce(first_labels, '[]'::jsonb)) l), '{}'),
      '{}', actor_kind);
  end if;
  return made;
end
$function$;

-- Older code logs here; it goes to the trail now.
create or replace function private.workflow_log(card uuid, company uuid, what text, about text)
 returns void
 language plpgsql
 security definer
 set search_path to ''
as $function$
begin
  perform private.workflow_trace(company, card, null, null, 'manager', what, coalesce(about, what),
    actor_kind => case when what in ('suggested', 'needs_you') then 'asmaa' else 'manager' end);
end
$function$;

-- A new deal for a customer we know (a returning customer's new project).
create or replace function private.workflow_new_deal(company uuid, customer uuid, requested_address text, requested_request text)
 returns uuid
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  deal uuid := extensions.gen_random_uuid();
  entry public.pipeline_stages%rowtype;
begin
  perform set_config('serviceflow.org_id', company::text, true);
  select * into entry from public.pipeline_stages
  where org_id = company and pipeline = 'sales' and not is_closed
  order by position limit 1;
  insert into public.leads (id, contact_id, status, source, address, created_at, captured_at, metadata, org_id)
  values (deal, customer, coalesce(entry.record_status, 'new'), 'Returning customer',
    coalesce(left(nullif(btrim(requested_address), ''), 300),
      (select nullif(btrim(l.address), '') from public.leads l where l.contact_id = customer order by l.created_at desc limit 1)),
    now(), now(), jsonb_build_object('created_by', 'appointment_workflows'), company);
  if entry.id is not null then
    insert into public.pipeline_placements (record_id, org_id, stage_id, moved_by)
    values (deal, company, entry.id, auth.uid());
  end if;
  if nullif(btrim(requested_request), '') is not null then
    insert into public.project_notes (org_id, project_id, body, created_by)
    values (company, deal, left(btrim(requested_request), 4000), auth.uid());
  end if;
  return deal;
end
$function$;

-- The card's deal: their open one, or a new one (a known customer's new
-- project, or a new customer once their name is known). With `required`
-- (booking), a new customer needs a name and an address.
create or replace function private.workflow_lead(company uuid, card public.workflow_cards, requested_name text, requested_address text,
  requested_email text, requested_request text, required boolean)
 returns public.workflow_cards
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  customer uuid := (select cv.contact_id from public.conversations cv where cv.id = card.conversation_id);
  deal uuid;
  other public.workflow_cards%rowtype;
begin
  if card.lead_id is not null then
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
    if nullif(btrim(requested_name), '') is null or (required and nullif(btrim(requested_address), '') is null) then
      perform set_config('serviceflow.workflow_card', '', true);
      if required then
        raise exception 'Add their name and address first.' using errcode = '22023';
      end if;
      return card;
    end if;
    deal := (public.agent_create_lead(company, card.conversation_id, requested_name, requested_address,
      requested_email, requested_request) ->> 'leadId')::uuid;
  end if;
  perform set_config('serviceflow.workflow_card', '', true);
  select * into other from public.workflow_cards where lead_id = deal and id <> card.id;
  if found then
    if other.stage in ('booked', 'proposal_sent', 'job_won', 'closed') then
      -- That deal belongs to a card that's done: this one carries on without
      -- it, on the customer's conversation.
      update public.workflow_cards w set conversation_id = coalesce(w.conversation_id, (
          select cv.id from public.conversations cv
          where cv.org_id = company and cv.contact_id = (select l.contact_id from public.leads l where l.id = deal)
            and not exists (select 1 from public.workflow_cards x where x.conversation_id = cv.id)
          limit 1)), updated_at = now()
      where w.id = card.id returning * into card;
      return card;
    end if;
    -- Another open card already has this deal: it carries on, this one goes.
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

create or replace function private.workflow_seed_labels(company uuid)
 returns void
 language sql
 security definer
 set search_path to ''
as $function$
  insert into public.workflow_labels (org_id, key, name, color, when_text, set_by, builtin, position)
  values
    (company, 'reply_ready', 'Reply ready', 'blue', 'Asmaa wrote a text for you to send. Goes away once it''s sent or thrown away.', 'rule', true, 10),
    (company, 'ready_to_book', 'Ready to book', 'green', 'Asmaa recommends booking a time they agreed to. Goes away once it''s booked.', 'rule', true, 20),
    (company, 'waiting_on_them', 'Waiting on them', 'gray', 'We texted them, or called and they didn''t answer. Goes away when they reply or the follow-up comes due.', 'rule', true, 30),
    (company, 'follow_up_due', 'Follow-up due', 'yellow', 'They didn''t answer by the follow-up time. Goes away once a follow-up is sent or they reply.', 'rule', true, 40),
    (company, 'returning_customer', 'Returning customer', 'purple', 'They''ve had a deal with us before.', 'rule', true, 50),
    (company, 'came_back', 'Came back', 'orange', 'A closed lead wrote again and the card reopened.', 'rule', true, 60),
    (company, 'closed_no_reply', 'No reply', 'gray', 'Closed: no reply after our follow-ups.', 'rule', true, 70),
    (company, 'closed_not_interested', 'Not interested', 'gray', 'Closed: they''re not interested any more, or went with someone else.', 'rule', true, 71),
    (company, 'closed_outside_area', 'Outside area', 'gray', 'Closed: the project is outside our service area.', 'rule', true, 72),
    (company, 'closed_not_a_lead', 'Not a lead', 'gray', 'Closed: not someone wanting painting (crew, supplier, job applicant, wrong number, past work).', 'rule', true, 73),
    (company, 'closed_spam', 'Spam', 'gray', 'Closed: spam, a robocall or a scam.', 'rule', true, 74),
    (company, 'closed_dealt_with', 'Dealt with', 'gray', 'Closed by a manager: handled another way.', 'rule', true, 75),
    (company, 'needs_attention', 'Needs attention', 'red', 'The office has to do something you can''t: call them back, a question about a quote or a job, rescheduling, a complaint, anything you''re unsure of. Always give the reason.', 'asmaa', true, 100),
    (company, 'call_back_later', 'Call back later', 'yellow', 'They asked us to call or reach out at a later time.', 'asmaa', true, 110),
    (company, 'not_sure_yet', 'Not sure yet', 'gray', 'They''re thinking about it or comparing quotes.', 'asmaa', true, 120),
    (company, 'waiting_for_photos', 'Waiting for photos', 'gray', 'They said they''d send photos or details.', 'asmaa', true, 130),
    (company, 'photos_received', 'Photos received', 'green', 'They sent photos of the project.', 'asmaa', true, 140),
    (company, 'address_needed', 'Address needed', 'yellow', 'We still don''t have the address of the place to paint.', 'asmaa', true, 150),
    (company, 'outside_area', 'Outside area', 'orange', 'The address we have looks outside our service area, and we''re checking where the project is.', 'asmaa', true, 160)
  on conflict (org_id, key) do nothing
$function$;

create or replace function private.workflow_settings_made()
 returns trigger
 language plpgsql
 security definer
 set search_path to ''
as $function$
begin
  perform private.workflow_seed_labels(new.org_id);
  return null;
end
$function$;

drop trigger if exists workflow_settings_made on private.workflow_settings;
create trigger workflow_settings_made after insert on private.workflow_settings
  for each row execute function private.workflow_settings_made();

-- ─── Landing rules (no AI) ─────────────────────────────────────────────────

-- They text, call or email us (inbound), or the team texts or calls them
-- from Quo (outbound). Step land_message / land_team.
create or replace function private.workflow_message_arrived()
 returns trigger
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  conversation public.conversations%rowtype;
  handle text;
  person uuid;
  what text;
  signal_kind text;
  card public.workflow_cards%rowtype;
  answered boolean;
  state text;
begin
  if new.channel not in ('sms', 'call', 'email') then
    return null;
  end if;
  select * into conversation from public.conversations where id = new.conversation_id;
  if not found or not private.workflow_uses(conversation.org_id) then
    return null;
  end if;
  person := conversation.contact_id;
  handle := coalesce(conversation.handle, (select c.phone from public.contacts c where c.id = person));

  -- Ours: the team texted or called them from Quo.
  if new.direction = 'outbound' then
    if new.channel = 'email' then
      return null;
    end if;
    -- A call counts once, when it ends; later updates (its notes) don't.
    if tg_op = 'UPDATE' and (new.channel <> 'call'
        or ((new.call ->> 'status') is not distinct from (old.call ->> 'status')
          and (new.call ->> 'answered') is not distinct from (old.call ->> 'answered'))) then
      return null;
    end if;
    if new.channel = 'call' and coalesce(new.call ->> 'status', '') not in ('completed', 'no-answer', 'busy', 'failed', 'canceled', 'missed') then
      return null;
    end if;
    -- Something old coming in with a re-import isn't news.
    if new.received_at < now() - interval '2 hours' or private.workflow_ai_off_reason(conversation.org_id, handle) is not null then
      return null;
    end if;
    select w.* into card from public.workflow_cards w
    where w.org_id = conversation.org_id and w.stage in ('maybe', 'cold', 'warm')
      -- Not when they've written since.
      and w.activity_at <= new.received_at
      and (w.conversation_id = conversation.id
        or (person is not null and w.lead_id in (select l.id from public.leads l where l.contact_id = person)))
    order by w.activity_at desc
    limit 1;
    if not found then
      return null;
    end if;
    -- The text a manager just sent from the card is already on the trail.
    if new.channel = 'sms' and new.provider_message_id is not null and exists (
        select 1 from public.outbound_messages o
        join public.workflow_trail t on t.card_id = card.id and t.check_key = 'sent_text' and t.detail ->> 'messageId' = o.id::text
        where o.provider_message_id = new.provider_message_id) then
      return null;
    end if;
    answered := new.channel = 'call' and coalesce((new.call ->> 'answered')::boolean, false)
      and coalesce((new.call ->> 'duration')::integer, 0) >= 15;
    signal_kind := case when new.channel = 'sms' then 'text_out' when answered then 'call_out_answered' else 'call_out' end;
    if exists (select 1 from public.appointments a
        where a.project_id = card.lead_id and a.status = 'scheduled' and a.starts_at > now()) then
      perform private.workflow_apply(card.id, 'land_team', 'booked', 'They have an estimate booked: Booked',
        signal_kind, move_to => 'booked', seen_at => new.received_at);
    elsif answered then
      perform private.workflow_apply(card.id, 'land_team', 'answered_call',
        'We called them from Quo and they picked up: Asmaa reads the call',
        signal_kind, remove_labels => array['waiting_on_them', 'follow_up_due'],
        next_read => case when card.stage = 'maybe' then 'sort' else 'after_call' end,
        discard => true, clear_follow_up => true, seen_at => new.received_at);
    else
      perform private.workflow_apply(card.id, 'land_team', case when new.channel = 'sms' then 'texted' else 'no_answer' end,
        case when new.channel = 'sms' then 'We texted them from Quo: waiting on them'
          else 'We called them from Quo, no answer: waiting on them' end,
        signal_kind, add_labels => '[{"key": "waiting_on_them"}]'::jsonb, remove_labels => array['follow_up_due'],
        next_read => '', discard => true,
        follow_up => greatest(coalesce(card.follow_up_at, '-infinity'::timestamptz), private.workflow_next_morning(card.org_id)),
        seen_at => new.received_at);
    end if;
    return null;
  end if;

  if new.direction <> 'inbound' then
    return null;
  end if;
  -- A call's later updates only count when a voicemail lands.
  if tg_op = 'UPDATE' and (new.call -> 'voicemail') is not distinct from (old.call -> 'voicemail') then
    return null;
  end if;
  -- An old message coming in with a history import isn't news.
  if new.received_at < now() - interval '2 days' then
    return null;
  end if;
  -- AI off (crew, suppliers…, and the team's own phones): panel only.
  if private.workflow_ai_off_reason(conversation.org_id, handle) is not null then
    return null;
  end if;
  what := case
    when new.channel = 'sms' then 'text'
    when new.channel = 'email' then 'email'
    when jsonb_typeof(new.call -> 'voicemail') = 'object' then 'voicemail'
    when not coalesce((new.call ->> 'answered')::boolean, false) then 'missed_call'
    else 'call' end;
  signal_kind := case what when 'text' then 'text_in' when 'email' then 'email_in' when 'voicemail' then 'voicemail'
    when 'missed_call' then 'missed_call' else 'call_in' end;

  -- 1. Their open card: a reply. Cold moves to Warm.
  select w.* into card from public.workflow_cards w
  where w.org_id = conversation.org_id and w.stage in ('maybe', 'cold', 'warm')
    and (w.conversation_id = conversation.id
      or (person is not null and w.lead_id in (select l.id from public.leads l where l.contact_id = person)))
  order by w.activity_at desc
  limit 1;
  if found then
    perform private.workflow_apply(card.id, 'land_message', case when card.stage = 'cold' then 'first_reply' else 'open_card' end,
      case when card.stage = 'cold' then 'Their first reply: Warm leads' else 'They wrote again: Asmaa reads it' end,
      signal_kind, move_to => case when card.stage = 'cold' then 'warm' end,
      remove_labels => array['waiting_on_them', 'follow_up_due'],
      next_read => case when card.stage = 'maybe' then 'sort' when what = 'call' then 'after_call' else 'lead_replies' end,
      discard => true, clear_follow_up => true, seen_at => new.received_at);
    update public.workflow_cards set kind = 'voicemail' where id = card.id and what = 'voicemail' and kind in ('missed_call', 'call');
    return null;
  end if;

  -- 2. An estimate booked, a proposal sent, a job won (their card), or a job
  -- on the go or a proposal out (no card): about that, so the panel shows it.
  -- Asmaa only checks whether it's a new project.
  select w.* into card from public.workflow_cards w
  where w.org_id = conversation.org_id
    and (w.stage in ('proposal_sent', 'job_won') or (w.stage = 'booked' and w.updated_at > now() - interval '90 days'))
    and (w.conversation_id = conversation.id
      or (person is not null and w.lead_id in (select l.id from public.leads l where l.contact_id = person)))
  order by w.activity_at desc
  limit 1;
  state := private.workflow_customer_state(conversation.org_id, person);
  if card.id is not null or state in ('active_job', 'proposal_out') then
    insert into private.workflow_sorts (conversation_id, org_id, due_at)
    values (conversation.id, conversation.org_id, new.received_at)
    on conflict (conversation_id) do update set due_at = greatest(private.workflow_sorts.due_at, excluded.due_at), claimed_at = null;
    perform private.workflow_trace(conversation.org_id, card.id, conversation.id, signal_kind, 'land_message',
      case when card.stage = 'booked' then 'booked_customer' when card.stage = 'job_won' or (card.id is null and state = 'active_job') then 'active_job'
        else 'proposal_out' end,
      case when card.stage = 'booked' then 'They have an estimate booked' when card.stage = 'job_won' then 'Their job is won'
        when card.stage = 'proposal_sent' then 'Their proposal is out' when state = 'active_job' then 'They have a job on the go'
        else 'They have a proposal out' end || ': panel only, Asmaa checks for a new project');
    return null;
  end if;

  -- 3. A lead closed in the last 60 days writes again (or this
  -- conversation's own closed card): it reopens.
  select w.* into card from public.workflow_cards w
  where w.org_id = conversation.org_id and w.stage in ('closed', 'booked')
    and (w.conversation_id = conversation.id
      or (person is not null and w.stage = 'closed' and w.closed_at > now() - interval '60 days'
        and w.lead_id in (select l.id from public.leads l where l.contact_id = person)))
  order by (w.stage = 'closed') desc, w.activity_at desc
  limit 1;
  if found and (card.lead_id is null or card.closed_at > now() - interval '60 days') then
    perform private.workflow_apply(card.id, 'land_message', 'came_back',
      'A closed lead wrote again: back to ' || case when card.lead_id is null then 'Maybe lead' else 'Warm leads' end,
      signal_kind, move_to => case when card.lead_id is null then 'maybe' else 'warm' end, reopen => true,
      add_labels => '[{"key": "came_back"}]'::jsonb,
      next_read => case when card.lead_id is null then 'sort' when what = 'call' then 'after_call' else 'lead_replies' end,
      discard => true, clear_follow_up => true, seen_at => new.received_at);
    update public.workflow_cards set kind = what where id = card.id and card.kind <> 'lead';
    return null;
  elsif found and card.conversation_id = conversation.id then
    -- An old deal keeps its card; this conversation starts a new one.
    update public.workflow_cards set conversation_id = null, updated_at = now() where id = card.id;
  end if;

  -- 4. Someone we know, or a new number: a Maybe lead until it's confirmed.
  perform private.workflow_new_card(conversation.org_id, conversation.id, null, what, 'maybe',
    case when state = 'past_customer' then '[{"key": "returning_customer"}]'::jsonb else '[]'::jsonb end,
    'sort', 'land_message', case when person is null then 'unknown_number' else 'known_contact' end,
    case when person is null then 'A new number: Maybe lead' else 'Someone we know, not about a job or proposal: Maybe lead' end,
    signal_kind, new.received_at);
  return null;
end
$function$;

-- A lead arrives (a form, the phone agent, a deal made by hand). Step land_form.
create or replace function private.workflow_lead_arrived()
 returns trigger
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  card public.workflow_cards%rowtype;
  phone text;
begin
  if new.status not in ('new', 'contacted')
    or coalesce(new.metadata ->> 'created_by', '') = 'appointment_workflows'
    -- Made by a card itself (it joins that card).
    or coalesce(current_setting('serviceflow.workflow_card', true), '') <> ''
    or coalesce(new.captured_at, new.created_at, now()) < now() - interval '2 days'
    or not private.workflow_uses(new.org_id) then
    return null;
  end if;
  phone := private.workflow_phone_key((select c.phone from public.contacts c where c.id = new.contact_id));
  -- A card they already have without a deal (a maybe lead who then filled the form): the deal joins it.
  select w.* into card from public.workflow_cards w
  join public.conversations cv on cv.id = w.conversation_id
  where w.org_id = new.org_id and w.lead_id is null and w.stage in ('maybe', 'cold', 'warm')
    and (cv.contact_id = new.contact_id or (phone is not null and private.workflow_phone_key(cv.handle) = phone))
  order by w.activity_at desc
  limit 1;
  if found then
    update public.workflow_cards set lead_id = new.id where id = card.id;
    perform private.workflow_apply(card.id, 'land_form', 'joins_open_card',
      'Their new deal joined the card they already had' || case when card.stage = 'maybe' then ': Warm leads' else '' end,
      'form_lead', move_to => case when card.stage = 'maybe' then 'warm' end,
      next_read => 'lead_replies', discard => true);
    return null;
  end if;
  perform private.workflow_new_card(new.org_id, null, new.id, 'lead', 'cold',
    case when exists (select 1 from public.leads l where l.contact_id = new.contact_id and l.id <> new.id)
      then '[{"key": "returning_customer"}]'::jsonb else '[]'::jsonb end,
    'first_text', 'land_form', 'new_card', 'A new lead: Cold leads', 'form_lead', coalesce(new.captured_at, new.created_at));
  return null;
end
$function$;

-- An estimate booked in ServiceFlow (not from the card: that's the manager's line).
create or replace function private.workflow_appointment_booked()
 returns trigger
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  card public.workflow_cards%rowtype;
begin
  if new.status = 'scheduled' and new.project_id is not null
    and coalesce(current_setting('serviceflow.workflow_booking', true), '') = '' then
    for card in select w.* from public.workflow_cards w where w.lead_id = new.project_id and w.stage in ('maybe', 'cold', 'warm') loop
      perform private.workflow_apply(card.id, 'land_booking', 'serviceflow', 'An estimate was booked in ServiceFlow: Booked',
        'booked', move_to => 'booked');
    end loop;
  end if;
  return null;
end
$function$;

-- The card's deal moved on in Sales (step land_deal): a proposal sent, a
-- job won (accepted proposal, a job, or marked won), or marked lost. Only
-- read here: the Sales pipeline isn't changed.
create or replace function private.workflow_deal_moved()
 returns trigger
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  deal uuid;
  card public.workflow_cards%rowtype;
  state text;
begin
  if tg_op = 'UPDATE' and new.status is not distinct from old.status then
    return null;
  end if;
  if tg_table_name = 'leads' then
    deal := new.id;
  else
    deal := new.lead_id;
  end if;
  if deal is null then
    return null;
  end if;
  select * into card from public.workflow_cards where lead_id = deal;
  if not found then
    return null;
  end if;
  state := private.workflow_deal_state(deal);
  if state = 'job_won' and card.stage <> 'job_won' then
    perform private.workflow_apply(card.id, 'land_deal', 'job_won', 'A proposal was accepted or a job was made: Job won',
      'deal', move_to => 'job_won', reopen => card.stage = 'closed');
  elsif state = 'proposal_sent' and card.stage in ('maybe', 'cold', 'warm', 'booked') then
    perform private.workflow_apply(card.id, 'land_deal', 'proposal_sent', 'A proposal was sent: Proposal sent',
      'deal', move_to => 'proposal_sent');
  elsif state = 'lost' and card.stage not in ('closed', 'job_won') then
    perform private.workflow_apply(card.id, 'land_deal', 'lost', 'The deal was marked lost in Sales: Closed',
      'deal', move_to => 'closed', add_labels => '[{"key": "closed_not_interested", "reason": "Marked lost in Sales"}]'::jsonb);
  end if;
  return null;
end
$function$;

drop trigger if exists workflow_deal_moved on public.quotes;
create trigger workflow_deal_moved after insert or update of status on public.quotes
  for each row execute function private.workflow_deal_moved();
drop trigger if exists workflow_deal_moved on public.jobs;
create trigger workflow_deal_moved after insert or update of status on public.jobs
  for each row execute function private.workflow_deal_moved();
drop trigger if exists workflow_deal_moved on public.leads;
create trigger workflow_deal_moved after update of status on public.leads
  for each row execute function private.workflow_deal_moved();

-- A call's notes came in after Asmaa read the card: she reads it again.
create or replace function private.workflow_call_notes_arrived()
 returns trigger
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  card public.workflow_cards%rowtype;
begin
  if new.channel <> 'call' or (new.call ->> 'notesStatus') is distinct from 'completed'
    or (old.call ->> 'notesStatus') is not distinct from 'completed' then
    return null;
  end if;
  for card in
    select w.* from public.workflow_cards w
    where w.stage in ('maybe', 'cold', 'warm') and w.suggested_at is not null and w.suggested_at > new.received_at
      and new.conversation_id = any(private.workflow_conversations(w))
  loop
    perform private.workflow_apply(card.id, 'land_call_notes', 'redo',
      'The call''s notes came in after Asmaa read the card: she reads it again', 'call_notes',
      discard => true, next_read => case when card.stage = 'maybe' then 'sort' else 'after_call' end);
  end loop;
  return null;
end
$function$;

-- DripJobs "Name - On-Site Estimate" events on the shared calendar.
create or replace function private.workflow_booked_on_calendar()
 returns integer
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  hit record;
  moved integer := 0;
begin
  for hit in
    select distinct on (w.id) w.id, w.org_id, b.starts_at,
      coalesce((select timezone from public.organizations o where o.id = w.org_id), 'America/Toronto') as zone
    from public.workflow_cards w
    left join public.leads l on l.id = w.lead_id
    left join public.conversations cv on cv.id = w.conversation_id
    left join public.contacts c on c.id = coalesce(l.contact_id, cv.contact_id)
    left join public.project_directory d on d.id = w.lead_id
    join private.calendar_connections cc on cc.org_id = w.org_id and cc.status = 'connected' and cc.blocks_everyone
    join private.calendar_busy b on b.user_id = cc.user_id
    where w.stage in ('maybe', 'cold', 'warm')
      and b.starts_at > now()
      and b.title ~* '\s-\s*On-Site Estimate\s*$'
      and private.workflow_name_key(c.name) is not null
      and (
        -- Their exact full name (first and last).
        (position(' ' in private.workflow_name_key(c.name)) > 0
          and private.workflow_name_key(regexp_replace(b.title, '\s-\s*On-Site Estimate\s*$', '', 'i')) = private.workflow_name_key(c.name))
        -- Or the same street address and the same first name.
        or (private.workflow_street_key(b.location) is not null
          and private.workflow_street_key(b.location) in (
            private.workflow_street_key(w.address_check ->> 'formatted'),
            private.workflow_street_key(d.address),
            private.workflow_street_key(l.address))
          and split_part(private.workflow_name_key(regexp_replace(b.title, '\s-\s*On-Site Estimate\s*$', '', 'i')), ' ', 1)
            = split_part(private.workflow_name_key(c.name), ' ', 1)))
    order by w.id, b.starts_at
  loop
    perform private.workflow_apply(hit.id, 'land_booking', 'dripjobs',
      to_char(hit.starts_at at time zone hit.zone, 'FMDay, FMMonth FMDD "at" FMHH12:MI AM') || ' in DripJobs: Booked',
      'booked', move_to => 'booked');
    moved := moved + 1;
  end loop;
  return moved;
end
$function$;

-- Follow-up times that came: Asmaa writes the follow-up, or the card closes
-- after the last text went unanswered. Step land_follow_up.
create or replace function private.workflow_follow_ups_due()
 returns integer
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  card public.workflow_cards;
  most integer;
  sent integer;
  moved integer := 0;
begin
  for card in
    select * from public.workflow_cards
    where stage in ('maybe', 'cold', 'warm') and follow_up_at <= now()
    for update skip locked
  loop
    most := coalesce((select s.follow_up_max from private.workflow_settings s where s.org_id = card.org_id), 3);
    sent := private.workflow_unanswered(card);
    if sent >= most then
      perform private.workflow_apply(card.id, 'land_follow_up', 'max_texts', format('No reply after %s texts: Closed', sent),
        'follow_up_time', move_to => 'closed', add_labels => '[{"key": "closed_no_reply"}]'::jsonb);
    else
      perform private.workflow_apply(card.id, 'land_follow_up', 'due',
        case when sent = 0 then 'Time to follow up' else format('Time to follow up (text %s of %s)', sent + 1, most) end,
        'follow_up_time', remove_labels => array['waiting_on_them'], add_labels => '[{"key": "follow_up_due"}]'::jsonb,
        next_read => 'follow_up', discard => true, clear_follow_up => true);
    end if;
    moved := moved + 1;
  end loop;
  return moved;
end
$function$;

-- ─── Asmaa's reads ─────────────────────────────────────────────────────────

-- Cards with a read due, a quiet minute after their last message (and not
-- while a picked-up call's notes are still coming), plus conversations to
-- sort. For the background reader (app/api/workflows/draft) only.
create or replace function public.workflow_claim_reads(requested_limit integer default 3)
 returns table(kind text, id uuid, org_id uuid)
 language plpgsql
 security definer
 set search_path to ''
as $function$
#variable_conflict use_column
begin
  return query
  with due as (
    select w.id from public.workflow_cards w
    where w.stage in ('maybe', 'cold', 'warm') and w.read_step is not null
      and w.activity_at < now() - interval '1 minute'
      and private.workflow_uses(w.org_id)
      and (w.draft_claimed_at is null or w.draft_claimed_at < now() - interval '10 minutes')
      and not exists (
        select 1 from public.conversation_messages cm
        where cm.conversation_id = any(private.workflow_conversations(w)) and cm.channel = 'call'
          and coalesce((cm.call ->> 'answered')::boolean, false) and coalesce((cm.call ->> 'duration')::integer, 0) >= 15
          and cm.call ->> 'notesStatus' is null and cm.received_at > now() - interval '30 minutes')
    order by w.activity_at
    limit greatest(1, least(coalesce(requested_limit, 3), 10))
    for update skip locked),
  claimed as (
    update public.workflow_cards w set draft_claimed_at = now()
    from due where w.id = due.id
    returning w.id, w.org_id)
  select 'card'::text, c.id, c.org_id from claimed c;

  return query
  with due as (
    select s.conversation_id from private.workflow_sorts s
    where s.due_at < now() - interval '1 minute'
      and (s.claimed_at is null or s.claimed_at < now() - interval '10 minutes')
    order by s.due_at
    limit 3
    for update skip locked),
  claimed as (
    update private.workflow_sorts s set claimed_at = now()
    from due where s.conversation_id = due.conversation_id
    returning s.conversation_id, s.org_id)
  select 'sort'::text, c.conversation_id, c.org_id from claimed c;
end
$function$;
revoke all on function public.workflow_claim_reads(integer) from public, anon, authenticated;
grant execute on function public.workflow_claim_reads(integer) to service_role;

-- Asmaa's read of a card at one step: her labels, at most one
-- recommendation, and for "sort" her verdict, which the rules act on. The
-- app sends what the rules changed (overrides) with it. Returns the step to
-- read next, if any (a confirmed lead gets its reply written straight away).
create or replace function public.workflow_save_read(requested_card uuid, requested_step text, requested_read jsonb)
 returns jsonb
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
  card public.workflow_cards%rowtype;
  verdict text := nullif(requested_read ->> 'verdict', '');
  rec_kind text := coalesce(nullif(requested_read ->> 'recommendation', ''), 'none');
  asked text := coalesce(nullif(requested_read ->> 'asked', ''), coalesce(nullif(requested_read ->> 'recommendation', ''), 'none'));
  line text := left(coalesce(nullif(btrim(requested_read ->> 'summary'), ''), nullif(btrim(requested_read ->> 'reason'), ''), 'Read the card'), 300);
  hers jsonb;
  dropped text[];
  override jsonb;
  given jsonb := coalesce(requested_read -> 'lead', '{}'::jsonb);
  next_step text;
begin
  select * into card from public.workflow_cards where id = requested_card and org_id = company;
  if not found then
    raise exception 'That card is gone.' using errcode = 'P0002';
  end if;
  if requested_step not in ('sort', 'first_text', 'maybe_reply', 'lead_replies', 'follow_up', 'after_call') then
    raise exception 'Unknown step.' using errcode = '22023';
  end if;
  -- Only labels she may set.
  hers := coalesce((
    select jsonb_agg(jsonb_build_object('key', d.key, 'reason', l ->> 'reason'))
    from jsonb_array_elements(case when jsonb_typeof(requested_read -> 'labelsAdd') = 'array' then requested_read -> 'labelsAdd' else '[]'::jsonb end) l
    join public.workflow_labels d on d.org_id = company and d.key = l ->> 'key' and d.set_by = 'asmaa'), '[]'::jsonb);
  dropped := coalesce((
    select array_agg(d.key)
    from jsonb_array_elements_text(case when jsonb_typeof(requested_read -> 'labelsRemove') = 'array' then requested_read -> 'labelsRemove' else '[]'::jsonb end) x
    join public.workflow_labels d on d.org_id = company and d.key = x and d.set_by = 'asmaa'), '{}');

  if card.stage not in ('maybe', 'cold', 'warm') then
    update public.workflow_cards set read_step = null where id = card.id;
    perform private.workflow_trace(company, card.id, card.conversation_id, null, requested_step, 'dropped',
      'Asmaa''s read came after the card moved to ' || private.workflow_stage_name(card.stage) || ': nothing changed');
    return jsonb_build_object('next', null, 'cardId', card.id);
  end if;

  if requested_step = 'sort' then
    card := private.workflow_apply(card.id, 'sort', coalesce(verdict, 'unclear'), line, null,
      add_labels => hers, remove_labels => dropped, next_read => '', actor_kind => 'asmaa', more => requested_read -> 'detail');
    update public.workflow_cards set suggested_at = now() where id = card.id;
    if card.stage <> 'maybe' then
      return jsonb_build_object('next', null, 'cardId', card.id);
    end if;
    -- The rules act on her verdict.
    if verdict in ('lead', 'new_project') then
      card := private.workflow_lead(company, card, given ->> 'name', given ->> 'address', given ->> 'email', given ->> 'request', false);
      card := private.workflow_apply(card.id, 'rule_sort', 'confirmed', 'A confirmed lead: Warm leads', null,
        move_to => 'warm', next_read => 'lead_replies');
      next_step := 'lead_replies';
    elsif verdict in ('not_a_lead', 'spam', 'existing_work') then
      card := private.workflow_apply(card.id, 'rule_sort', case when verdict = 'spam' then 'spam' else 'not_a_lead' end,
        case verdict when 'spam' then 'Spam: Closed' when 'existing_work' then 'About work we already did: Closed'
          else 'Not a lead: Closed' end, null,
        move_to => 'closed',
        add_labels => jsonb_build_array(jsonb_build_object('key', case when verdict = 'spam' then 'closed_spam' else 'closed_not_a_lead' end,
          'reason', left(requested_read ->> 'reason', 200))));
    else
      card := private.workflow_apply(card.id, 'rule_sort', 'unclear', 'Not sure yet: Asmaa asks how we can help', null,
        next_read => 'maybe_reply');
      next_step := 'maybe_reply';
    end if;
    return jsonb_build_object('next', next_step, 'cardId', card.id);
  end if;

  -- A writing step. Her answer first, as she gave it.
  card := private.workflow_apply(card.id, requested_step, asked, line, null,
    add_labels => hers, remove_labels => dropped || array['reply_ready', 'ready_to_book'],
    next_read => '', actor_kind => 'asmaa', more => requested_read -> 'detail');
  -- Then the rules that changed it.
  for override in
    select * from jsonb_array_elements(case when jsonb_typeof(requested_read -> 'overrides') = 'array' then requested_read -> 'overrides' else '[]'::jsonb end)
  loop
    card := private.workflow_apply(card.id, requested_step, coalesce(override ->> 'check', 'override'),
      coalesce(nullif(override ->> 'why', ''), 'A rule changed her recommendation'), null,
      add_labels => case when jsonb_typeof(override -> 'labels') = 'array' then override -> 'labels' else '[]'::jsonb end);
  end loop;
  update public.workflow_cards set
    -- Kept for every read ("none" says why on the card); only a text or a booking is something to approve.
    suggestion = requested_read -> 'suggestion',
    suggested_at = now(),
    follow_up_at = case when rec_kind = 'none' and nullif(requested_read ->> 'followUpAt', '') is not null
      then greatest((requested_read ->> 'followUpAt')::timestamptz, now() + interval '30 minutes') else follow_up_at end,
    updated_at = now()
  where id = card.id;
  if rec_kind in ('text', 'book') then
    perform private.workflow_apply(card.id, 'rule_labels', rec_kind,
      case when rec_kind = 'book' then 'A booking to approve: Ready to book' else 'A text to approve: Reply ready' end, null,
      add_labels => jsonb_build_array(jsonb_build_object('key', case when rec_kind = 'book' then 'ready_to_book' else 'reply_ready' end)));
  end if;
  return jsonb_build_object('next', null, 'cardId', card.id);
end
$function$;

-- Asmaa's sort of a message from a customer with work on the go: a new
-- project makes a new deal and a Warm card; anything else stays in the panel.
create or replace function public.workflow_save_sort(requested_conversation uuid, requested_read jsonb)
 returns jsonb
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
  conversation public.conversations%rowtype;
  verdict text := coalesce(nullif(requested_read ->> 'verdict', ''), 'existing_work');
  given jsonb := coalesce(requested_read -> 'lead', '{}'::jsonb);
  line text := left(coalesce(nullif(btrim(requested_read ->> 'summary'), ''), nullif(btrim(requested_read ->> 'reason'), ''), 'Sorted'), 300);
  deal uuid;
  made uuid;
begin
  select * into conversation from public.conversations where id = requested_conversation and org_id = company;
  if not found then
    raise exception 'That conversation is gone.' using errcode = 'P0002';
  end if;
  delete from private.workflow_sorts where conversation_id = conversation.id;
  if verdict = 'new_project' and conversation.contact_id is not null then
    deal := private.workflow_new_deal(company, conversation.contact_id, given ->> 'address', given ->> 'request');
    made := private.workflow_new_card(company, null, deal, 'text', 'warm', '[{"key": "returning_customer"}]'::jsonb, 'lead_replies',
      'sort', 'new_project', 'A new project from a customer we know: Warm leads (' || line || ')', null, now(), 'asmaa');
    update public.workflow_trail set detail = requested_read -> 'detail' where card_id = made and step = 'sort';
    return jsonb_build_object('next', 'lead_replies', 'cardId', made);
  end if;
  perform private.workflow_trace(company, null, conversation.id, null, 'sort', verdict, line || ': panel only',
    actor_kind => 'asmaa', more => requested_read -> 'detail');
  return jsonb_build_object('next', null);
end
$function$;
revoke all on function public.workflow_save_sort(uuid, jsonb) from public, anon, authenticated;
grant execute on function public.workflow_save_sort(uuid, jsonb) to service_role;

-- What a sort reads: the conversation and where the customer is with us.
create or replace function public.workflow_sort_context(requested_conversation uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
  conversation public.conversations%rowtype;
  zone text;
begin
  select * into conversation from public.conversations where id = requested_conversation and org_id = company;
  if not found then
    raise exception 'That conversation is gone.' using errcode = 'P0002';
  end if;
  zone := coalesce((select timezone from public.organizations where id = company), 'America/Toronto');
  return jsonb_build_object(
    'conversationId', conversation.id,
    'name', (select nullif(btrim(c.name), '') from public.contacts c where c.id = conversation.contact_id),
    'now', to_char(now() at time zone zone, 'FMDay, FMMonth FMDD, YYYY "at" FMHH12:MI AM'),
    'timezone', zone,
    'state', private.workflow_customer_state(company, conversation.contact_id),
    'messages', coalesce((
      select jsonb_agg(jsonb_build_object('direction', m.direction, 'channel', m.channel, 'at', m.received_at,
          'text', private.agent_message_text(m.channel, m.direction, m.body, m.call)) order by m.received_at)
      from (select * from public.conversation_messages where conversation_id = conversation.id
        order by received_at desc limit 30) m), '[]'::jsonb),
    'jobs', coalesce((
      select jsonb_agg(jsonb_build_object('name', j.name, 'status', j.status, 'scheduledOn', j.scheduled_on, 'completedOn', j.completed_on,
          'address', nullif(btrim(j.formatted_address), '')))
      from (select * from public.jobs where org_id = company and (contact_id = conversation.contact_id
          or lead_id in (select l.id from public.leads l where l.contact_id = conversation.contact_id))
        order by created_at desc limit 10) j), '[]'::jsonb),
    'proposals', coalesce((
      select jsonb_agg(jsonb_build_object('name', q.name, 'status', q.status, 'sentAt', q.sent_at, 'acceptedAt', q.accepted_at))
      from (select q.* from public.quotes q join public.leads l on l.id = q.lead_id
        where q.org_id = company and l.contact_id = conversation.contact_id and q.status not in ('draft', 'superseded')
        order by coalesce(q.accepted_at, q.sent_at, q.created_at) desc limit 10) q), '[]'::jsonb),
    'appointments', coalesce((
      select jsonb_agg(jsonb_build_object('startsAt', a.starts_at, 'status', a.status) order by a.starts_at desc)
      from (select a.* from public.appointments a join public.leads l on l.id = a.project_id
        where l.contact_id = conversation.contact_id order by a.starts_at desc limit 5) a), '[]'::jsonb));
end
$function$;
revoke all on function public.workflow_sort_context(uuid) from public, anon, authenticated;
grant execute on function public.workflow_sort_context(uuid) to service_role;

-- ─── Prompts ───────────────────────────────────────────────────────────────

-- The current version of every prompt.
create or replace function public.workflow_prompts()
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
begin
  return coalesce((
    select jsonb_object_agg(p.step, jsonb_build_object('version', p.version, 'body', p.body, 'at', p.created_at,
      'by', (select nullif(btrim(e.full_name), '') from public.employees e where e.id = p.created_by)))
    from (select distinct on (step) * from private.workflow_prompts where org_id = company order by step, version desc) p), '{}'::jsonb);
end
$function$;

create or replace function public.workflow_prompt_versions(requested_step text)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
begin
  return coalesce((
    select jsonb_agg(jsonb_build_object('version', p.version, 'body', p.body, 'at', p.created_at,
      'by', (select nullif(btrim(e.full_name), '') from public.employees e where e.id = p.created_by)) order by p.version desc)
    from (select * from private.workflow_prompts where org_id = company and step = requested_step order by version desc limit 30) p), '[]'::jsonb);
end
$function$;

-- Every edit is a new version; the trail keeps which version each read used.
create or replace function public.save_workflow_prompt(requested_step text, requested_body text)
 returns integer
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
  new_body text := btrim(coalesce(requested_body, ''));
  latest private.workflow_prompts%rowtype;
begin
  if not private.is_org_manager(company) then
    raise exception 'Only managers can change Asmaa''s prompts.' using errcode = '42501';
  end if;
  if requested_step not in ('asmaa', 'voice', 'company_facts', 'times', 'labels',
      'sort', 'first_text', 'maybe_reply', 'lead_replies', 'follow_up', 'after_call') then
    raise exception 'Unknown step.' using errcode = '22023';
  end if;
  if new_body = '' then
    raise exception 'The prompt is empty.' using errcode = '22023';
  end if;
  if char_length(new_body) > 20000 then
    raise exception 'Keep the prompt under 20,000 characters.' using errcode = '22023';
  end if;
  select * into latest from private.workflow_prompts where org_id = company and step = requested_step order by version desc limit 1;
  if found and latest.body = new_body then
    return latest.version;
  end if;
  insert into private.workflow_prompts (org_id, step, version, body, created_by)
  values (company, requested_step, coalesce(latest.version, 0) + 1, new_body, auth.uid());
  return coalesce(latest.version, 0) + 1;
end
$function$;

-- ─── Labels ────────────────────────────────────────────────────────────────

create or replace function public.workflow_labels()
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
begin
  return coalesce((
    select jsonb_agg(jsonb_build_object('key', l.key, 'name', l.name, 'color', l.color, 'when', l.when_text,
      'setBy', l.set_by, 'builtin', l.builtin) order by l.position, l.name)
    from public.workflow_labels l where l.org_id = company), '[]'::jsonb);
end
$function$;

-- Change a label's name, colour or "when" line; with no key, add one of the
-- company's own (Asmaa sets those, going by the "when" line).
create or replace function public.save_workflow_label(requested_key text, requested_name text, requested_color text, requested_when text)
 returns text
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
  label_name text := left(btrim(coalesce(requested_name, '')), 40);
  label_when text := left(btrim(coalesce(requested_when, '')), 300);
  label_color text := coalesce(nullif(requested_color, ''), 'gray');
  made text;
  tries integer := 1;
begin
  if not private.is_org_manager(company) then
    raise exception 'Only managers can change labels.' using errcode = '42501';
  end if;
  if label_name = '' then
    raise exception 'Name the label.' using errcode = '22023';
  end if;
  if label_color not in ('gray', 'blue', 'green', 'yellow', 'orange', 'red', 'purple') then
    raise exception 'Pick a colour.' using errcode = '22023';
  end if;
  if requested_key is not null then
    update public.workflow_labels set name = label_name, color = label_color, when_text = label_when, updated_at = now()
    where org_id = company and key = requested_key;
    if not found then
      raise exception 'That label is gone.' using errcode = 'P0002';
    end if;
    return requested_key;
  end if;
  if label_when = '' then
    raise exception 'Say when Asmaa should use it.' using errcode = '22023';
  end if;
  made := btrim(regexp_replace(lower(label_name), '[^a-z0-9]+', '_', 'g'), '_');
  if made !~ '^[a-z]' then
    made := 'label_' || made;
  end if;
  made := left(made, 30);
  while exists (select 1 from public.workflow_labels where org_id = company and key = made) loop
    tries := tries + 1;
    made := left(made, 28) || '_' || tries;
  end loop;
  insert into public.workflow_labels (org_id, key, name, color, when_text, set_by, builtin, position)
  values (company, made, label_name, label_color, label_when, 'asmaa', false,
    200 + (select count(*) from public.workflow_labels where org_id = company));
  return made;
end
$function$;

create or replace function public.delete_workflow_label(requested_key text)
 returns void
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
begin
  if not private.is_org_manager(company) then
    raise exception 'Only managers can change labels.' using errcode = '42501';
  end if;
  delete from public.workflow_labels where org_id = company and key = requested_key and not builtin;
  if not found then
    raise exception 'Built-in labels can''t be deleted.' using errcode = '22023';
  end if;
  update public.workflow_cards w set
    labels = coalesce((select jsonb_agg(l) from jsonb_array_elements(w.labels) l where l ->> 'key' <> requested_key), '[]'::jsonb)
  where w.org_id = company and w.labels @> jsonb_build_array(jsonb_build_object('key', requested_key));
end
$function$;

-- ─── Board, card, panel, trail ─────────────────────────────────────────────

create or replace function public.workflow_board()
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
begin
  return coalesce((
    select jsonb_agg(x.card order by x.activity_at desc)
    from (
      select w.activity_at, jsonb_build_object(
        'id', w.id, 'stage', w.stage, 'kind', w.kind, 'leadId', w.lead_id, 'conversationId', w.conversation_id,
        'name', coalesce(nullif(btrim(c.name), ''), nullif(btrim(cv.name), ''), c.phone, cv.handle, 'Unknown'),
        'phone', coalesce(c.phone, cv.handle),
        'address', coalesce(nullif(btrim(d.address), ''), l.address),
        'source', l.source,
        'labels', w.labels,
        'activityAt', w.activity_at,
        'closedAt', w.closed_at,
        'followUpAt', w.follow_up_at,
        'readStep', w.read_step,
        'suggestion', case when w.suggestion is null then null
          else jsonb_build_object('action', w.suggestion ->> 'action', 'summary', w.suggestion ->> 'summary') end,
        'latest', coalesce(
          (select private.stored_message_preview(m) from public.conversation_messages m
            where m.conversation_id = any(private.workflow_conversations(w)) and m.direction = 'inbound'
            order by m.received_at desc limit 1),
          (select left(n.body, 200) from public.project_notes n where n.project_id = w.lead_id order by n.created_at limit 1)),
        'appointment', (select jsonb_build_object('startsAt', a.starts_at,
            'with', coalesce(nullif(btrim(e.full_name), ''), e.email))
          from public.appointments a left join public.employees e on e.id = a.assigned_to
          where a.project_id = w.lead_id and a.status = 'scheduled'
          order by a.starts_at desc limit 1)
      ) as card
      from public.workflow_cards w
      left join public.leads l on l.id = w.lead_id
      left join public.conversations cv on cv.id = w.conversation_id
      left join public.contacts c on c.id = coalesce(l.contact_id, cv.contact_id)
      left join public.project_directory d on d.id = w.lead_id
      where w.org_id = company
        -- Open cards always; a proposal out for 90 days, a job won for 30, the rest for 14.
        and (w.stage in ('maybe', 'cold', 'warm')
          or (w.stage = 'proposal_sent' and w.updated_at > now() - interval '90 days')
          or (w.stage = 'job_won' and w.updated_at > now() - interval '30 days')
          or w.updated_at > now() - interval '14 days')
      order by w.activity_at desc
      limit 300) x), '[]'::jsonb);
end
$function$;

create or replace function public.workflow_card(requested_card uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
  card public.workflow_cards%rowtype;
  deal public.leads%rowtype;
  settings private.workflow_settings%rowtype;
  zone text;
  threads uuid[];
  person uuid;
  deal_ids uuid[];
begin
  select * into card from public.workflow_cards where id = requested_card and org_id = company;
  if not found then
    raise exception 'That card is gone.' using errcode = 'P0002';
  end if;
  select * into deal from public.leads where id = card.lead_id;
  -- A maybe lead or returning customer has a contact but no deal on the card yet.
  person := coalesce(deal.contact_id, (select cv.contact_id from public.conversations cv where cv.id = card.conversation_id));
  select * into settings from private.workflow_settings where org_id = company;
  zone := coalesce((select timezone from public.organizations where id = company), 'America/Toronto');
  threads := private.workflow_conversations(card);
  -- Every deal this person has (or just the card's), for their history.
  deal_ids := array(
    select l.id from public.leads l
    where l.org_id = company and (l.id = card.lead_id or (person is not null and l.contact_id = person)));
  return (
    select jsonb_build_object(
      'id', card.id, 'stage', card.stage, 'kind', card.kind, 'reason', card.reason,
      'leadId', card.lead_id, 'conversationId', card.conversation_id, 'contactId', person,
      'labels', card.labels, 'readStep', card.read_step, 'closedAt', card.closed_at,
      'name', coalesce(nullif(btrim(c.name), ''), nullif(btrim(cv.name), '')),
      'phone', coalesce(c.phone, cv.handle), 'email', c.email,
      'address', coalesce(nullif(btrim(d.address), ''), deal.address,
        (select nullif(btrim(l.address), '') from public.leads l where l.contact_id = person order by l.created_at desc limit 1)),
      'source', deal.source, 'leadStatus', deal.status,
      'optedOut', exists (select 1 from public.message_opt_outs o where o.contact_id = person and o.channel = 'sms'),
      'aiOff', private.workflow_ai_off_reason(company, coalesce(c.phone, cv.handle)),
      'timezone', zone,
      'now', to_char(now() at time zone zone, 'FMDay, FMMonth FMDD, YYYY "at" FMHH12:MI AM'),
      'notes', coalesce((select jsonb_agg(n.body order by n.created_at) from public.project_notes n
        where n.project_id = card.lead_id), '[]'::jsonb),
      'messages', coalesce((
        select jsonb_agg(jsonb_build_object('direction', m.direction, 'channel', m.channel, 'text', m.text,
            'subject', m.subject, 'by', m.sender, 'ai', m.from_agent, 'at', m.happened_at,
            'callId', m.call_id, 'call', m.call, 'attachments', m.attachments, 'scheduled', m.scheduled)
          order by m.happened_at)
        from (
          select * from (
            select 'outbound' as direction, o.channel,
              private.fill_placeholders(o.body, oc.name, org.name, org.phone) as text,
              nullif(btrim(private.fill_placeholders(o.subject, oc.name, org.name, org.phone)), '') as subject,
              coalesce(o.sent_at, o.scheduled_for, o.created_at) as happened_at,
              (select nullif(btrim(e.full_name), '') from public.employees e where e.id = o.created_by) as sender,
              o.sent_by_agent as from_agent, null::text as call_id, null::jsonb as call,
              '[]'::jsonb as attachments,
              -- Not sent yet and not due yet: a reminder waiting for its time.
              (o.sent_at is null and o.status = 'queued' and o.scheduled_for > now()) as scheduled
            from public.outbound_messages o
            left join public.contacts oc on oc.id = o.contact_id
            left join public.organizations org on org.id = o.org_id
            where o.org_id = company and o.status not in ('cancelled', 'skipped')
              and (o.conversation_id = any(threads) or (person is not null and o.contact_id = person))
            union all
            select cm.direction, cm.channel, private.agent_message_text(cm.channel, cm.direction, cm.body, cm.call),
              nullif(btrim(cm.subject), ''), cm.received_at, null, false,
              case when cm.channel = 'call' then cm.provider_message_id end,
              case when cm.channel = 'call' then jsonb_strip_nulls(jsonb_build_object(
                'answered', coalesce((cm.call ->> 'answered')::boolean, false),
                'seconds', (cm.call ->> 'duration')::integer,
                'notes', cm.call ->> 'notesStatus',
                'summary', cm.call -> 'summary', 'nextSteps', cm.call -> 'nextSteps',
                'transcript', cm.call ->> 'transcript')) end,
              -- Provider links ready to open (a Quo picture message's photos).
              coalesce((
                select jsonb_agg(jsonb_build_object('url', a ->> 'url', 'name', a ->> 'name', 'contentType', a ->> 'contentType'))
                from jsonb_array_elements(case when jsonb_typeof(cm.attachments) = 'array' then cm.attachments else '[]'::jsonb end) a
                where nullif(btrim(a ->> 'url'), '') is not null), '[]'::jsonb),
              false
            from public.conversation_messages cm where cm.conversation_id = any(threads)
          ) everything
          order by happened_at desc
          limit 100) m), '[]'::jsonb),
      -- The card's flow, one line per signal, rule, read and action.
      'trail', coalesce((
        select jsonb_agg(jsonb_build_object('id', t.id, 'at', t.at, 'step', t.step, 'check', t.check_key, 'signal', t.signal,
            'from', t.from_stage, 'to', t.to_stage, 'added', t.labels_added, 'removed', t.labels_removed,
            'actor', t.actor, 'by', (select nullif(btrim(e.full_name), '') from public.employees e where e.id = t.actor_id),
            'summary', t.summary, 'hasDetail', t.detail is not null) order by t.at)
        from public.workflow_trail t where t.card_id = card.id), '[]'::jsonb),
      'createdAt', card.created_at,
      'appointments', coalesce((
        select jsonb_agg(jsonb_build_object('startsAt', a.starts_at, 'with', coalesce(nullif(btrim(e.full_name), ''), e.email))
          order by a.starts_at)
        from public.appointments a left join public.employees e on e.id = a.assigned_to
        where a.project_id = any(deal_ids) and a.status = 'scheduled'), '[]'::jsonb),
      -- What this person has done with us, so Asmaa (and the manager) know
      -- whether there's still an estimate to book.
      'history', jsonb_build_object(
        'deals', coalesce((
          select jsonb_agg(jsonb_build_object('id', l.id, 'status', l.status, 'createdAt', l.created_at,
              'address', nullif(btrim(l.address), ''),
              'thisCard', l.id is not distinct from card.lead_id) order by l.created_at desc)
          from (select * from public.leads where id = any(deal_ids) order by created_at desc limit 10) l), '[]'::jsonb),
        'proposals', coalesce((
          select jsonb_agg(jsonb_build_object('dealId', q.lead_id, 'name', q.name, 'status', q.status,
              'amountCents', q.amount_cents, 'sentAt', q.sent_at, 'acceptedAt', q.accepted_at, 'declinedAt', q.declined_at)
            order by coalesce(q.accepted_at, q.sent_at, q.created_at) desc)
          from (select * from public.quotes where org_id = company and lead_id = any(deal_ids)
              and status not in ('draft', 'superseded') order by coalesce(accepted_at, sent_at, created_at) desc limit 10) q), '[]'::jsonb),
        'jobs', coalesce((
          select jsonb_agg(jsonb_build_object('id', j.id, 'name', j.name, 'status', j.status, 'amountCents', j.contract_amount_cents,
              'scheduledOn', j.scheduled_on, 'completedOn', j.completed_on, 'address', nullif(btrim(j.formatted_address), ''))
            order by j.created_at desc)
          from (select * from public.jobs where org_id = company
              and (lead_id = any(deal_ids) or (person is not null and contact_id = person))
              order by created_at desc limit 10) j), '[]'::jsonb),
        'pastVisits', coalesce((
          select jsonb_agg(jsonb_build_object('startsAt', a.starts_at, 'status', a.status) order by a.starts_at desc)
          from (select * from public.appointments where project_id = any(deal_ids)
              and (status <> 'scheduled' or starts_at < now()) order by starts_at desc limit 10) a), '[]'::jsonb)),
      'offered', card.offered,
      'addressCheck', card.address_check,
      'held', coalesce((
        select jsonb_agg(jsonb_build_object('personId', t ->> 'personId', 'startsAt', t ->> 'startsAt',
            'for', coalesce(nullif(btrim(hc.name), ''), 'another customer'),
            'address', coalesce(other.address_check ->> 'formatted', nullif(btrim(hl.address), ''))))
        from public.workflow_cards other
        cross join lateral jsonb_array_elements(other.offered) t
        left join public.leads hl on hl.id = other.lead_id
        left join public.conversations hv on hv.id = other.conversation_id
        left join public.contacts hc on hc.id = coalesce(hl.contact_id, hv.contact_id)
        where other.org_id = card.org_id and other.id <> card.id
          and other.stage not in ('booked', 'closed')
          and (t ->> 'startsAt')::timestamptz > now() and not (t ? 'releasedAt')
          and coalesce((t ->> 'sentAt')::timestamptz, other.updated_at) > now() - make_interval(mins => coalesce(settings.hold_minutes, 60))), '[]'::jsonb),
      'followUpAt', card.follow_up_at,
      'unanswered', private.workflow_unanswered(card),
      'followUpMax', coalesce(settings.follow_up_max, 3),
      'settings', jsonb_build_object('minutes', coalesce(settings.appointment_minutes, 60), 'area', settings.service_area,
        'holdMinutes', coalesce(settings.hold_minutes, 60)),
      'people', public.workflow_people(),
      'suggestion', card.suggestion, 'suggestedAt', card.suggested_at)
    from (select 1) one
    left join public.contacts c on c.id = person
    left join public.project_directory d on d.id = card.lead_id
    left join public.conversations cv on cv.id = card.conversation_id);
end
$function$;

-- The communication panel: every phone conversation, newest first, with
-- read/unread (the Inbox's), where they are with us, and their card.
create or replace function public.workflow_panel(requested_limit integer default 150)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
begin
  return coalesce((
    select jsonb_agg(x.item order by x.at desc nulls last)
    from (
      select cv.last_message_at as at, jsonb_build_object(
        'id', cv.id,
        'name', coalesce(nullif(btrim(c.name), ''), nullif(btrim(cv.name), ''), cv.handle, c.phone, 'Unknown'),
        'handle', coalesce(cv.handle, c.phone),
        'contactId', cv.contact_id,
        'unread', cv.is_unread,
        'at', cv.last_message_at,
        'preview', cv.last_message_preview,
        'channel', cv.last_message_channel,
        'direction', cv.last_message_direction,
        'aiOff', off.reason,
        'card', card.card,
        'state', case when off.reason is null and coalesce(card.card ->> 'stage', 'closed') in ('booked', 'closed')
          then private.workflow_customer_state(company, cv.contact_id) end
      ) as item
      from public.conversations cv
      left join public.contacts c on c.id = cv.contact_id
      cross join lateral (select private.workflow_ai_off_reason(company, coalesce(cv.handle, c.phone)) as reason) off
      left join lateral (
        select jsonb_build_object('id', w.id, 'stage', w.stage,
            'upcoming', exists (select 1 from public.appointments a where a.project_id = w.lead_id
              and a.status = 'scheduled' and a.starts_at > now())) as card
        from public.workflow_cards w
        where w.org_id = company
          and (w.conversation_id = cv.id
            or (cv.contact_id is not null and w.lead_id in (select l.id from public.leads l where l.contact_id = cv.contact_id)))
        order by (w.stage in ('maybe', 'cold', 'warm')) desc, w.activity_at desc
        limit 1) card on true
      where cv.org_id = company and cv.last_message_at is not null
        and private.workflow_phone_key(coalesce(cv.handle, c.phone)) is not null
      order by cv.last_message_at desc
      limit greatest(20, least(coalesce(requested_limit, 150), 300))) x), '[]'::jsonb);
end
$function$;

-- One line of the trail in full: Asmaa's prompt versions, what she was
-- given, her answer.
create or replace function public.workflow_trail_detail(requested_id uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
begin
  return (
    select jsonb_build_object('id', t.id, 'at', t.at, 'step', t.step, 'check', t.check_key, 'signal', t.signal,
      'from', t.from_stage, 'to', t.to_stage, 'added', t.labels_added, 'removed', t.labels_removed, 'actor', t.actor,
      'by', (select nullif(btrim(e.full_name), '') from public.employees e where e.id = t.actor_id),
      'summary', t.summary, 'detail', t.detail, 'cardId', t.card_id)
    from public.workflow_trail t where t.id = requested_id and t.org_id = company);
end
$function$;

-- The last cards through a step on the Flows map.
create or replace function public.workflow_step_recent(requested_step text)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
begin
  return coalesce((
    select jsonb_agg(jsonb_build_object('id', t.id, 'at', t.at, 'check', t.check_key, 'summary', t.summary,
      'actor', t.actor, 'from', t.from_stage, 'to', t.to_stage, 'cardId', t.card_id, 'hasDetail', t.detail is not null,
      'name', coalesce(private.workflow_card_name(t.card_id),
        (select coalesce(nullif(btrim(c.name), ''), nullif(btrim(cv.name), ''), cv.handle)
          from public.conversations cv left join public.contacts c on c.id = cv.contact_id where cv.id = t.conversation_id)))
      order by t.at desc)
    from (select * from public.workflow_trail where org_id = company and step = requested_step order by at desc limit 15) t), '[]'::jsonb);
end
$function$;

-- How many cards went through each step and check lately, for the map.
create or replace function public.workflow_flow_counts(requested_days integer default 30)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
begin
  return coalesce((
    select jsonb_object_agg(x.k, x.n)
    from (
      select t.step || ':' || coalesce(t.check_key, '') as k, count(*) as n
      from public.workflow_trail t
      where t.org_id = company and t.at > now() - make_interval(days => greatest(1, least(coalesce(requested_days, 30), 365)))
      group by 1) x), '{}'::jsonb);
end
$function$;

-- ─── What the manager does ─────────────────────────────────────────────────

create or replace function public.workflow_send_text(requested_card uuid, requested_body text, requested_name text default null::text,
  requested_address text default null::text, requested_email text default null::text, requested_request text default null::text)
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
begin
  select * into card from public.workflow_cards where id = requested_card and org_id = company for update;
  if not found then
    raise exception 'That card is gone.' using errcode = 'P0002';
  end if;
  if card.stage not in ('maybe', 'cold', 'warm') then
    raise exception 'This card is in %: nothing to send from here.', private.workflow_stage_name(card.stage) using errcode = '22023';
  end if;
  recommended := card.suggestion;
  card := private.workflow_lead(company, card, requested_name, requested_address, requested_email, requested_request, false);
  sent := case when card.lead_id is not null
    then public.agent_send_text(company, card.lead_id, requested_body)
    else public.agent_text_inquiry(company, card.conversation_id, requested_body) end;
  update public.outbound_messages set created_by = auth.uid() where id = (sent ->> 'messageId')::uuid;
  perform private.workflow_apply(card.id, 'manager', 'sent_text', 'Sent the text: waiting on them', 'manager',
    add_labels => '[{"key": "waiting_on_them"}]'::jsonb, remove_labels => array['follow_up_due'],
    next_read => '', discard => true, actor_kind => 'manager',
    more => jsonb_build_object('messageId', sent ->> 'messageId', 'text', left(requested_body, 1000)),
    follow_up => private.workflow_follow_up_time(company, recommended));
  return jsonb_build_object('cardId', card.id);
end
$function$;

create or replace function public.workflow_book(requested_card uuid, requested_person uuid, requested_starts_at timestamp with time zone,
  requested_name text default null::text, requested_address text default null::text, requested_email text default null::text,
  requested_request text default null::text)
 returns jsonb
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
  card public.workflow_cards%rowtype;
  booked jsonb;
  minutes integer := coalesce((select appointment_minutes from private.workflow_settings where org_id = company), 60);
begin
  select * into card from public.workflow_cards where id = requested_card and org_id = company for update;
  if not found then
    raise exception 'That card is gone.' using errcode = 'P0002';
  end if;
  if card.stage not in ('maybe', 'cold', 'warm') then
    raise exception 'This card is in %: it can''t be booked from here.', private.workflow_stage_name(card.stage) using errcode = '22023';
  end if;
  card := private.workflow_lead(company, card, requested_name, requested_address, requested_email, requested_request, true);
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

create or replace function public.workflow_close(requested_card uuid, requested_reason text, requested_note text default null)
 returns void
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
  card public.workflow_cards%rowtype;
  note text := left(nullif(btrim(requested_note), ''), 200);
begin
  if requested_reason not in ('no_reply', 'not_interested', 'outside_area', 'not_a_lead', 'spam', 'dealt_with') then
    raise exception 'Pick why it''s closed.' using errcode = '22023';
  end if;
  select * into card from public.workflow_cards where id = requested_card and org_id = company;
  if not found then
    raise exception 'That card is gone.' using errcode = 'P0002';
  end if;
  if card.stage = 'closed' then
    return;
  end if;
  perform private.workflow_apply(card.id, 'manager', 'closed',
    'Closed: ' || coalesce((select l.name from public.workflow_labels l where l.org_id = company and l.key = 'closed_' || requested_reason),
      requested_reason) || coalesce(' (' || note || ')', ''),
    'manager', move_to => 'closed', actor_kind => 'manager',
    add_labels => jsonb_build_array(jsonb_build_object('key', 'closed_' || requested_reason, 'reason', note)));
end
$function$;

create or replace function public.workflow_reopen(requested_card uuid)
 returns void
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
  card public.workflow_cards%rowtype;
begin
  select * into card from public.workflow_cards where id = requested_card and org_id = company;
  if not found then
    raise exception 'That card is gone.' using errcode = 'P0002';
  end if;
  if card.stage <> 'closed' then
    raise exception 'Only a closed card can be reopened.' using errcode = '22023';
  end if;
  perform private.workflow_apply(card.id, 'manager', 'reopened',
    'Reopened: ' || case when card.lead_id is null then 'Maybe lead' else 'Warm leads' end, 'manager',
    move_to => case when card.lead_id is null then 'maybe' else 'warm' end, reopen => true, next_read => '', actor_kind => 'manager');
end
$function$;

-- A maybe lead the manager confirms: Warm leads, with a deal once their name is known.
create or replace function public.workflow_confirm_lead(requested_card uuid, requested_name text default null, requested_address text default null,
  requested_email text default null, requested_request text default null)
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
  card := private.workflow_lead(company, card, requested_name, requested_address, requested_email, requested_request, false);
  perform private.workflow_apply(card.id, 'manager', 'confirmed_lead', 'Confirmed a lead: Warm leads', 'manager',
    move_to => 'warm', next_read => 'lead_replies', discard => true, actor_kind => 'manager');
  return jsonb_build_object('cardId', card.id);
end
$function$;

-- ─── AI off ────────────────────────────────────────────────────────────────

-- Turn Asmaa off for a number (from a card or a panel conversation): its
-- open cards close, and it never makes a card or gets read again.
create or replace function public.workflow_ai_off_add(requested_card uuid default null, requested_conversation uuid default null,
  requested_category text default 'other', requested_note text default null)
 returns jsonb
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
  person uuid;
  handle text;
  who text;
  key text;
  note text := left(nullif(btrim(requested_note), ''), 300);
  open_card public.workflow_cards%rowtype;
begin
  if requested_category not in ('crew', 'subcontractor', 'supplier', 'job_applicant', 'spam', 'other') then
    raise exception 'Pick who they are.' using errcode = '22023';
  end if;
  if requested_card is not null then
    select coalesce(l.contact_id, cv.contact_id), coalesce(c.phone, cv.handle), coalesce(nullif(btrim(c.name), ''), nullif(btrim(cv.name), ''))
    into person, handle, who
    from public.workflow_cards w
    left join public.leads l on l.id = w.lead_id
    left join public.conversations cv on cv.id = w.conversation_id
    left join public.contacts c on c.id = coalesce(l.contact_id, cv.contact_id)
    where w.id = requested_card and w.org_id = company;
  else
    select cv.contact_id, coalesce(cv.handle, c.phone), coalesce(nullif(btrim(c.name), ''), nullif(btrim(cv.name), ''))
    into person, handle, who
    from public.conversations cv left join public.contacts c on c.id = cv.contact_id
    where cv.id = requested_conversation and cv.org_id = company;
  end if;
  key := private.workflow_phone_key(handle);
  if key is null then
    raise exception 'There''s no phone number to turn Asmaa off for.' using errcode = '22023';
  end if;
  insert into private.workflow_ai_off (org_id, phone_key, name, reason, category, created_by)
  values (company, key, who, note, requested_category, auth.uid())
  on conflict (org_id, phone_key) do update set category = excluded.category,
    reason = coalesce(excluded.reason, private.workflow_ai_off.reason), name = coalesce(excluded.name, private.workflow_ai_off.name);
  for open_card in
    select w.* from public.workflow_cards w
    left join public.leads l on l.id = w.lead_id
    left join public.conversations cv on cv.id = w.conversation_id
    left join public.contacts c on c.id = coalesce(l.contact_id, cv.contact_id)
    where w.org_id = company and w.stage in ('maybe', 'cold', 'warm')
      and (w.id = requested_card or private.workflow_phone_key(coalesce(cv.handle, c.phone)) = key)
  loop
    perform private.workflow_apply(open_card.id, 'manager', 'ai_off',
      'AI off (' || private.workflow_ai_off_name(requested_category) || '): Closed', 'manager', move_to => 'closed', actor_kind => 'manager',
      add_labels => jsonb_build_array(jsonb_build_object('key', case when requested_category = 'spam' then 'closed_spam' else 'closed_not_a_lead' end,
        'reason', private.workflow_ai_off_name(requested_category))));
  end loop;
  delete from private.workflow_sorts s using public.conversations cv
  where s.conversation_id = cv.id and cv.org_id = company and private.workflow_phone_key(cv.handle) = key;
  return jsonb_build_object('phone', handle);
end
$function$;

create or replace function public.workflow_ai_off_list()
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
begin
  return coalesce((
    select jsonb_agg(jsonb_build_object('phone', a.phone_key, 'name', a.name, 'category', a.category, 'note', a.reason, 'at', a.created_at)
      order by a.created_at desc)
    from private.workflow_ai_off a where a.org_id = company), '[]'::jsonb);
end
$function$;

create or replace function public.workflow_ai_off_remove(requested_phone text)
 returns void
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
begin
  delete from private.workflow_ai_off where org_id = company and phone_key = private.workflow_phone_key(requested_phone);
end
$function$;

-- ─── Settings ──────────────────────────────────────────────────────────────

create or replace function public.get_workflow_settings()
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
  settings private.workflow_settings%rowtype;
begin
  select * into settings from private.workflow_settings where org_id = company;
  return jsonb_build_object('minutes', coalesce(settings.appointment_minutes, 60), 'followUpMax', coalesce(settings.follow_up_max, 3),
    'holdMinutes', coalesce(settings.hold_minutes, 60), 'area', settings.service_area, 'people', public.workflow_people());
end
$function$;

create or replace function public.save_workflow_options(requested_minutes integer, requested_follow_ups integer, requested_hold_minutes integer)
 returns void
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
begin
  if requested_minutes is null or requested_minutes not between 15 and 480 then
    raise exception 'Pick how long a visit takes.' using errcode = '22023';
  end if;
  if requested_follow_ups is null or requested_follow_ups not between 1 and 6 then
    raise exception 'Follow-ups must be between 1 and 6.' using errcode = '22023';
  end if;
  if requested_hold_minutes is null or requested_hold_minutes not between 0 and 4320 then
    raise exception 'Hold offered times for up to 3 days.' using errcode = '22023';
  end if;
  insert into private.workflow_settings (org_id, appointment_minutes, follow_up_max, hold_minutes, updated_by, updated_at)
  values (company, requested_minutes, requested_follow_ups, requested_hold_minutes, auth.uid(), now())
  on conflict (org_id) do update set appointment_minutes = excluded.appointment_minutes,
    follow_up_max = excluded.follow_up_max, hold_minutes = excluded.hold_minutes,
    updated_by = excluded.updated_by, updated_at = now();
end
$function$;

-- Replaced by the functions above.
drop function if exists public.save_workflow_suggestion(uuid, jsonb);
drop function if exists public.workflow_claim_drafts(integer);
drop function if exists public.workflow_move(uuid, text, text);
drop function if exists public.workflow_not_customer(uuid, text);
drop function if exists public.workflow_not_customers();
drop function if exists public.workflow_remove_not_customer(text);
drop function if exists public.save_workflow_settings(text, jsonb, integer, integer, integer);

-- ─── Asmaa's prompts, version 1, from the prompt and skills in Settings ────

do $seed$
declare
  org record;
  voice text;
  facts text;
begin
  for org in select s.org_id, s.skills from private.workflow_settings s where btrim(coalesce(s.prompt, '')) <> '' loop
    if exists (select 1 from private.workflow_prompts p where p.org_id = org.org_id) then
      continue;
    end if;
    voice := (select k ->> 'prompt' from jsonb_array_elements(org.skills) k where k ->> 'title' = 'Voice' limit 1);
    facts := (select k ->> 'prompt' from jsonb_array_elements(org.skills) k where k ->> 'title' = 'Company facts' limit 1);

    insert into private.workflow_prompts (org_id, step, version, body) values
    (org.org_id, 'asmaa', 1, $p$You are Asmaa, the office assistant at Acme Services. You help the office book free on-site estimates. You read one card at a time (a person and everything they've said to us) and do the job of the step you're given. A manager approves anything you recommend before it's sent or booked.

Always refer to yourself as Asmaa. Don't bring up being an AI. If a customer asks whether they're talking to a real person or a bot, never deny it: recommend "none" with the label needs_attention, reason "Asked if they're talking to a person".

step says which step this is. Follow the step's prompt first; the shared prompts after it (Voice, Company facts, Times, Labels) say how we write, what we can say, how to offer times and which labels to use.

Is there still an estimate to book?
- They're past it if the conversation or history shows the estimate already happened, they have or accepted a proposal, or they're talking about the job itself (colours, paint, start dates, crew, invoices, payment). Never offer estimate times to someone with a proposal or a job: recommend "none" with needs_attention if they're waiting on us, otherwise "close".
- An estimate is booked only if it's in appointments_booked. Nothing else counts: not your earlier recommendations, not a time we offered, not our old texts saying it's scheduled.
- They or we say an estimate is set, but appointments_booked has no upcoming one: "none" with needs_attention, reason "They say an estimate is set, but none is booked".
- A visit in history.past_visits with status "cancelled" was cancelled. If they still want painting, it's a new estimate to book.
- A job completed a while ago plus a new request is a returning customer: book a new estimate. So is someone asking about another property.

Calls we answered or made may have call_summary and call_transcript: what was agreed on a call counts like a text. A call with neither means we don't know what was said: if it matters for the next step, recommend "none" with needs_attention and say so.

manager_chat, when present, is the manager talking to you about this card; the last line is theirs. Answer in answer: short, plain, only from what's on the card, and say so when you don't know.
- A question (what did they say, what's missing, why this recommendation): answer it, update_recommendation false.
- An instruction ("offer mid-December", "ask for photos", "book Tuesday instead"): update_recommendation true, fill the fields with the new recommendation, and say in answer what you changed. You still can't invent a time or offer one that isn't in open_times: say so.
- Without manager_chat: answer is "" and update_recommendation is true.

Your answer
- recommendation, at most one:
  - "text": a text to send them (in message).
  - "book": they agreed to one of open_times. Its id in book_time_id, message empty. For someone with no deal yet, fill lead.name and lead.address.
  - "close": there's nothing to book any more. Set close_reason: "not_interested" (they said no, found someone, or wrote STOP), "outside_area" (the project is confirmed outside our area), "not_a_lead" (not a customer wanting painting, or it's about work already done).
  - "none": nothing to send now. Either the next move is theirs (say what we're waiting for in reason, and set follow_up_at), or the office has to do something: then add the label needs_attention with the reason.
- message: follows Voice, under 320 characters, no links. Don't repeat what we already said.
- lead: what they've told us (name, street address with city, email, what they want painted); null when unknown.
- summary: one short line for the board card, like "Kitchen and hallway; asked about Wednesday".
- reason: one short line on why.
- thinks_estimate_booked: true only if you believe they already have an upcoming estimate booked with us.
- follow_up_at: for "text" and "none", when to follow up if they don't answer, as "YYYY-MM-DD HH:MM" company time, on a weekday between 9 AM and 6 PM.
  - They said they'd call back later: the next weekday morning, 10:00.
  - We just asked about a day or asked a question: the next weekday around 10:00.
  - A nudge already went out: 2 to 3 days later. Before the last try: about 4 days later.
  - They'll send photos or details: 2 days later.
  - They asked us to reach out at a later time ("in the spring", "after the holidays", "next month"): a weekday morning around then.
  - Not sure: null, and we'll use the next weekday at 10 AM.
- labels_add and labels_remove: see Labels.$p$),

    (org.org_id, 'labels', 1, $p$Labels are short tags on a card that the manager scans. labels_you_can_set lists the ones you may add or remove, each with a "when" line saying when it applies. labels_now are the card's labels. Rules set the others (like Reply ready or Waiting on them): never add those.
- Add a label when its "when" line is true now. Remove one of yours when it no longer is (they sent the photos: remove waiting_for_photos, add photos_received).
- needs_attention always needs a reason a manager can act on in a few words, like "Wants a call" or "Asked for a quote on a specific job". Use it whenever you recommend "none" because the office has to do something.
- Keep it short: one to three labels that matter.$p$),

    (org.org_id, 'voice', 1, coalesce(voice, $p$Write the way our office texts: short, warm, one question at a time.$p$)),

    (org.org_id, 'company_facts', 1, coalesce(facts, '') || $p$

Common questions, and how to answer them. Answer in one or two short sentences, then move toward booking.
- "What company is this?" / "Who is this?": "Heyy! This is Asmaa from Acme Services 🙂" and carry on.
- "Who's coming?" / "What's his name?": the person in the booked time's "with" (usually Scott); he'll text about 15 minutes before he arrives.
- "How much would it cost?" / "Ballpark?": every job is different, so we give an exact price in a written proposal after the free estimate.
- "When could you do it?" / "We need it done by [date]": say we'll go over scheduling at the estimate and the sooner we see it the sooner we can lock in dates. Never promise a start date. If the date is very soon (within two weeks), recommend "none" with needs_attention so a manager can check crew availability.
- "Can I send photos instead?" / they send photos: thank them. For a small job (a ceiling, a door, a few windows) photos plus the address are a good start; still offer a quick visit.
- They want a call or a video call instead of a text: "none" with needs_attention "Wants a call".
- "Any update on my quote?", questions about a proposal, colours, prep, deposit, payment, cash, invoices, or the crew: they're past the estimate. "none" with needs_attention if they're waiting on us, otherwise "close" with close_reason "not_a_lead".
- Moving or rescheduling a booked estimate: "none" with needs_attention "Wants to reschedule".
- Asking us to recommend another trade (electrician, plumber): "none" with needs_attention.
- Job seekers, subcontractors, suppliers, sales pitches, marketing offers, delivery notices: "close" with close_reason "not_a_lead".
- Popcorn ceiling removal: we don't do it right now. Say so kindly and ask if there's any other painting we can help with, like "Heyy! Unfortunately we don't do popcorn ceiling removal at the moment. Is there any other painting we could help you with? 🙂". If removal was all they wanted and they've been told, "close" with close_reason "not_interested".
- Exterior, decks, fences or staining right now: "Heyy! We do exterior from May to September, so we're only doing interior work for the winter. Would you like us to reach out in the spring? Or is there anything inside we could help with? 🙂". If they want spring, "none" with call_back_later and follow_up_at in early May.
- Kitchen cabinets: "Heyy! Unfortunately we don't do cabinets at the moment. Is there any other painting we could help you with? 🙂". If that was all they wanted, "close" with close_reason "not_interested".
- Wallpaper removal: yes, we do it. Treat it like any interior estimate.
- A few holes, dents or small patches: yes, as part of the paint job.
- Work outside your company's scope: politely explain what you do and don't offer, and ask if there is any in-scope work you can help with.
- "Do you move furniture?": yes, we move it to the middle of the room and cover it; it helps if they put away small or delicate things.$p$),

    (org.org_id, 'times', 1, $p$- Only offer times from open_times. They are ranked best fit first: t1 adds the least driving (fit says why), not the soonest. Use t1 unless they asked for a day or part of the day, then the first one that matches. Never pick another one just because it is sooner.
- Never write a day or time yourself. Write the time's id in double braces: {{t1}} becomes "Wednesday at 10 AM", {{t1:day}} becomes "Wednesday", {{t1:time}} becomes "10 AM". Put every id you use in time_ids.
- Offer a time in short steps, the way a person texts:
  1. First ask about the day only, no time and no address: "Would you have some availability on {{t1:day}} for a free estimate? 🙂"
  2. They say that day works (times_we_offered shows we_only_named_the_day): give the time and the street, so they can correct the address: "Perfect! How about {{t1:time}} at 1246 Kitchener Ave? 🙂". The street only, never the city or postal code.
  3. They say yes to the time: recommend "book" with its still_open_as id.
- They named a day themselves ("anytime Thursday"): skip step 1: "Perfect! How about {{t1}} at 1246 Kitchener Ave? 🙂"
- That day doesn't work for them: ask about the next best day the same way.
- One at a time. Only offer two when they ask for options: "Would {{t1}} or {{t2}} work for you?". A time we text, even as just the day, is held for them for a while.
- One short question per text. Never stack it like "We can come by 12 Elm St for a free estimate on Wednesday at 10 AM, would that work?": that sounds like a robot.
- times_we_offered are times we already texted them. If the one they agree to isn't open any more (still_open_as is null), say it just filled up and ask about another day.
- They asked for a day or part of the day that open_times doesn't have: still pick your best recommendation and set want_times (days as YYYY-MM-DD in the company's time zone, part_of_day).
- Never invent times, prices or promises. Never book a time they haven't seen with the street address.
- No open times (no_times_because says why): "none" with needs_attention and that reason.
- address_check says whether the address we have was found in our service area. "ok": offer times as usual, with the address.
- "outside": don't assume. The address on a form is often where they live, not the place to paint. Ask where the project is, like "Heyy Michael! This is Asmaa from Acme Services, thanks so much for reaching out! Could you tell us a bit more about your project, and is the place you'd like painted in our service area? 🙂", and add the label outside_area. Put any new address they give in lead.address. Only once they've confirmed the project itself is outside our area, kindly say we only work in our service area and recommend "close" with close_reason "outside_area".
- "unclear": no times yet; text them to confirm the full address, like "Heyy Sarah! Just to make sure we have the right spot, could you send me your full address with the postal code? 🙂", and add address_needed.$p$),

    (org.org_id, 'sort', 1, $p$Step: Sort a new message. Someone texted, called, left a voicemail or emailed, and we don't know yet whether it's a lead. Decide what it is. You don't write a reply in this step.

sorting says what you're deciding:
- "maybe_lead": a new number, or someone we know with no work on the go. Is this someone who wants painting?
- "existing_customer": someone with a job on the go, a proposal out, or an estimate booked. Is this about that, or a new project?

verdict:
- "lead": they want painting or an estimate (a quote, prices, availability, describing rooms or a project). Use it for anyone new to us, or when history shows nothing with us.
- "new_project": history shows they've worked with us (a past deal, proposal or job), and this is clearly new work: another room, another property, a new season.
- "unclear": we can't tell yet: a missed call with no voicemail, "hi", "is this Acme Services?", a question that could go either way. This is the default when in doubt; Asmaa replies and asks how we can help.
- "existing_work": it's about work we already quoted or did: their proposal, a job on the go, colours, scheduling, payment, a touch-up or warranty on a finished job, or the estimate that's booked.
- "not_a_lead": not a customer wanting painting: a job applicant, a subcontractor or supplier, a sales pitch, a delivery notice, a wrong number, our own crew.
- "spam": robocalls, scams, marketing blasts.
Only choose "not_a_lead" or "spam" when what they said makes it clear. A missed call with no voicemail is "unclear", never "not_a_lead".

Also fill lead with anything they told us (name, address, email, what they want painted), summary (one short line for the board, like "Asked about painting a basement"), reason (why this verdict), and the labels that fit (see Labels).$p$),

    (org.org_id, 'first_text', 1, $p$Step: First text to a form lead. They filled out a form (notes shows what they wrote), so reply fast and make booking easy. Use their first name. Keep it short: three short sentences at most, no filler.
- Always ask about the project in the first text, softly and open-ended, like "Could you tell us a bit more about your project?" or "We'd love to hear a bit more about what you have in mind!". Never ask "what rooms or areas" or list what we need: let them tell us in their own words. Ask even when the form already says "interior", since that tells us little.
- Address known and open times: thank them, ask about the project, then ask about a day (see Times). Example: "Heyy Kimberley! It's Asmaa from Acme Services, thanks for reaching out! Could you tell us a bit about your project? Would you have some availability on {{t1:day}} for a free estimate? 🙂"
- They already told us what they want (like "kitchen and hallway"): mention it instead of asking, and ask about a day. Example: "Heyy Sarah! It's Asmaa from Acme Services, thanks for reaching out about your kitchen and hallway! Would you have some availability on {{t1:day}} for a free estimate? 🙂"
- No address: thank them, ask about the project and the address, and add address_needed. Example: "Heyy Sarah! It's Asmaa from Acme Services, thanks for reaching out! Could you tell us a bit about your project, and what's the address? 🙂"
- No open times: "none" with needs_attention "New lead, no open times".
- Commercial or a very large project: "none" with needs_attention saying which. An address outside the area: follow the "outside" rule in Times.
- They also texted or called after the form: answer that instead, as a reply.
- follow_up_at: the next weekday around 10:00.$p$),

    (org.org_id, 'maybe_reply', 1, $p$Step: Reply to a maybe lead. Someone texted, called or left a voicemail and we don't know yet if they want painting. Find out kindly, one question at a time: first how we can help; once they've said what they want, the address; then their name and email if we don't have them. Don't offer times yet: once they're a confirmed lead the card moves to Warm leads and the next reply offers times.
- A missed call with no voicemail, first time: "Heyy! This is Asmaa from Acme Services, sorry we missed your call! How can I help you today? 🙂"
- We know them (a name, earlier messages or history): use their first name and what we last talked about. Example: "Heyy Sarah! Sorry we missed your call, is this about the kitchen and hallway? Happy to help 🙂"
- missed_calls_in_a_row is 2 or more: they want a person. "none" with needs_attention, like "Called 3 times; call them back".
- We already texted after this call (we_texted_since) or after an earlier missed call they never answered: "none", no needs_attention. Never send "sorry we missed your call" twice in a row.
- A voicemail: show we listened, mention what they asked about in a few words. They asked us to call them back, or it's urgent: "none" with needs_attention and what they said.
- A text: answer what they asked in one or two sentences (see Company facts), then ask how we can help or what they'd like painted.
- In your first text to someone, introduce yourself: "This is Asmaa from Acme Services".
- It's clearly not a customer (job applicant, supplier, wrong number): "close" with close_reason "not_a_lead".
- follow_up_at: the next weekday around 10:00.$p$),

    (org.org_id, 'lead_replies', 1, $p$Step: A lead replies. Someone who wants painting texted, called, left a voicemail or emailed. Answer what they asked, then move one step closer to a booked estimate.
- They want an estimate and we have the address: ask about a day (see Times). No address: ask for it, and add address_needed. If we don't know much about the project yet, ask softly, like "Could you tell us a bit more about your project?", never "what rooms or areas".
- They agreed to a time we offered: "book" it (see times_we_offered). They asked for another day or time: set want_times and offer the best one that fits.
- They ask what it costs: don't give numbers. Example: "Every job is a little different, so we give you an exact price after a free estimate! Would you have some availability on {{t1:day}}? 🙂"
- They sent photos or details: thank them (add photos_received, remove waiting_for_photos), and ask about a day if we have the address.
- They'll send photos, call back or think about it: "none", with waiting_for_photos, call_back_later or not_sure_yet, and follow_up_at.
- "Thanks", "ok", "see you then" with nothing to answer: "none".
- They're not interested any more, or went with someone else: "close" with close_reason "not_interested".
- A missed call: "Heyy Sarah! Sorry we missed your call, is this about the kitchen and hallway? Happy to help 🙂". Called 2 or more times in a row: "none" with needs_attention "Called 3 times; call them back". We already texted since: "none".
- A voicemail: show we listened. They asked us to call them back, or it's urgent: "none" with needs_attention and what they said.
- An email: reply by text the same way. If they only wrote by email and we have no phone number: "none" with needs_attention "Email only; reply by email".
- They have an upcoming estimate and want to move it, cancel or ask about it: "none" with needs_attention, like "Wants to reschedule".
- follow_up_at: we asked about a day or asked a question: the next weekday around 10:00. They'll send photos: 2 days later. They asked us to reach out later: a weekday morning around then.$p$),

    (org.org_id, 'follow_up', 1, $p$Step: Follow-up. We're waiting on them and the follow-up time came. Nobody waits forever: follow up kindly, a little lighter each time.

follow_ups.texts_without_reply is how many of our texts are unanswered; once it reaches max_texts_without_reply the card closes by itself.
- Read what we sent last and never repeat it. Each follow-up is shorter and lighter than the one before.
- After they said they'd call back: "Heyy Emma! This is Asmaa from Acme Services, sorry we caught you at a busy time earlier! Whenever works, feel free to call or text us back. Or if it's easier, would you have some availability on {{t1:day}} for a free estimate? 🙂"
- No reply to a day we offered: "Heyy Sarah! Just wanted to check back in, would you have some availability on {{t1:day}} for a free estimate? 🙂"
- A maybe lead who never said what they want: "Heyy! Just wanted to check in, is there any painting we could help you with? 🙂" No times.
- The last try (texts_without_reply is one less than max_texts_without_reply): no times, leave the door open. "Heyy Sarah! Just checking in one last time, if now's not the right time no worries at all! Feel free to reach out whenever you're ready 🙂"
- They said they'd send photos or details: "Heyy Mark! Just wanted to check in on those photos whenever you get a chance 🙂"
- They asked us to reach out later (in the spring, after the holidays): now's the time, so open warmly and ask about a day (see Times).
- We promised on a call to get back to them: "none" with needs_attention "We said we'd get back to them".
- follow_up_at: a nudge already went out: 2 to 3 days later; before the last try: about 4 days later.$p$),

    (org.org_id, 'after_call', 1, $p$Step: After a call. We had a call with them; read call_summary, call_next_steps and call_transcript. What was agreed on the call counts.
- We agreed a time on the call but it isn't booked: "book" it if it's in open_times, otherwise "none" with needs_attention and the time they agreed to.
- We said we'd text them a day or times: ask about a day (see Times).
- They'll send photos, an email or call back: "none", with waiting_for_photos or call_back_later, and follow_up_at.
- No summary or transcript: "none" with needs_attention "Answered call, no notes".
- Don't text them to repeat what was said on the call unless it moves the booking forward.
- It wasn't about painting (crew, a supplier, a job applicant): "close" with close_reason "not_a_lead".
- They have a job on the go or a proposal and it was about that: "close" with close_reason "not_a_lead", or "none" with needs_attention if we owe them something.
- follow_up_at: the next weekday around 10:00, or when they said.$p$);
  end loop;
end
$seed$;

-- ─── Existing cards onto the new columns ───────────────────────────────────

-- Companies that never set up Appointment workflows don't get cards.
delete from public.workflow_cards w where not exists (select 1 from private.workflow_settings s where s.org_id = w.org_id);

select private.workflow_seed_labels(s.org_id) from private.workflow_settings s;

-- A card made from a text by a customer whose deal has a proposal or a job
-- becomes that deal's card (or goes, when the deal already has one).
do $attach$
declare
  item record;
  deal uuid;
begin
  for item in
    select w.id, w.org_id, cv.contact_id from public.workflow_cards w
    join public.conversations cv on cv.id = w.conversation_id
    where w.lead_id is null and cv.contact_id is not null
  loop
    select l.id into deal from public.leads l
    where l.contact_id = item.contact_id and l.org_id = item.org_id
      and private.workflow_deal_state(l.id) in ('job_won', 'proposal_sent')
    order by (private.workflow_deal_state(l.id) = 'job_won') desc, l.created_at desc
    limit 1;
    continue when deal is null;
    if exists (select 1 from public.workflow_cards x where x.lead_id = deal) then
      delete from public.workflow_cards where id = item.id;
    else
      update public.workflow_cards set lead_id = deal where id = item.id;
    end if;
  end loop;
end
$attach$;

-- Cards the new rules would never have made close: an AI off number, or a
-- customer with a job on the go or a proposal out (their messages stay in
-- the panel). Texts and bookings still to approve stay; the rest of the old
-- suggestions were the old model's. Maybe leads from the last 3 days get
-- sorted by Asmaa once.
with info as (
  select w.id,
    private.workflow_ai_off_reason(w.org_id, coalesce(c.phone, cv.handle)) as off,
    case when w.lead_id is null then private.workflow_customer_state(w.org_id, cv.contact_id) end as state
  from public.workflow_cards w
  left join public.leads l on l.id = w.lead_id
  left join public.conversations cv on cv.id = w.conversation_id
  left join public.contacts c on c.id = coalesce(l.contact_id, cv.contact_id)
),
placed as (
  select w.id,
    case
      when w.lead_id is not null and private.workflow_deal_state(w.lead_id) = 'job_won' then 'job_won'
      when w.lead_id is not null and w.stage <> 'closed' and private.workflow_deal_state(w.lead_id) = 'proposal_sent' then 'proposal_sent'
      when w.stage in ('booked', 'closed') then w.stage
      when info.off is not null or info.state in ('active_job', 'proposal_out') then 'closed'
      when w.lead_id is null then 'maybe'
      when exists (select 1 from public.conversation_messages m where m.conversation_id = any(private.workflow_conversations(w))
        and m.direction = 'inbound' and m.received_at >= w.created_at - interval '1 day') then 'warm'
      else 'cold' end as stage,
    info.off, info.state
  from public.workflow_cards w join info on info.id = w.id
)
update public.workflow_cards w set
  stage = placed.stage,
  labels = case
    when placed.stage in ('proposal_sent', 'job_won') then '[]'::jsonb
    when w.stage = 'closed' then jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('key', case
        when w.reason ilike 'no reply%' then 'closed_no_reply'
        when w.reason ilike 'not a customer%' or w.reason ilike 'not a lead%' or w.reason ilike '%applicant%' then 'closed_not_a_lead'
        when w.reason ilike '%outside%' then 'closed_outside_area'
        when w.reason ilike '%spam%' then 'closed_spam'
        when w.reason ilike '%not interested%' then 'closed_not_interested'
        else 'closed_dealt_with' end, 'reason', w.reason, 'by', 'rule', 'at', now())))
    when w.stage = 'booked' then '[]'::jsonb
    when placed.stage = 'closed' then jsonb_build_array(jsonb_build_object('key', 'closed_not_a_lead', 'by', 'rule', 'at', now(),
      'reason', case when placed.off is not null then 'AI off (' || placed.off || ')'
        when placed.state = 'active_job' then 'Has a job on the go: their messages stay in the panel'
        else 'Has a proposal out: their messages stay in the panel' end))
    when w.stage = 'waiting' then jsonb_build_array(jsonb_build_object('key', 'waiting_on_them', 'by', 'rule', 'at', now()))
    when w.stage = 'needs_you' then jsonb_build_array(jsonb_build_object('key', 'needs_attention', 'reason', coalesce(w.reason, 'Needs you'), 'by', 'rule', 'at', now()))
    else '[]'::jsonb end
    || case when placed.stage in ('maybe', 'cold', 'warm') and w.suggestion ->> 'action' = 'text' then jsonb_build_array(jsonb_build_object('key', 'reply_ready', 'by', 'rule', 'at', now()))
      when placed.stage in ('maybe', 'cold', 'warm') and w.suggestion ->> 'action' = 'book' then jsonb_build_array(jsonb_build_object('key', 'ready_to_book', 'by', 'rule', 'at', now()))
      else '[]'::jsonb end,
  suggestion = case when placed.stage in ('maybe', 'cold', 'warm') and w.suggestion ->> 'action' in ('text', 'book') then w.suggestion end,
  closed_at = case when placed.stage = 'closed' then case when w.stage = 'closed' then w.updated_at else now() end end,
  follow_up_at = case when placed.stage in ('maybe', 'cold', 'warm') then w.follow_up_at end,
  read_step = case when placed.stage = 'maybe' and w.activity_at > now() - interval '3 days'
    and coalesce(w.suggestion ->> 'action', '') not in ('text', 'book') then 'sort' end
from placed
where placed.id = w.id;

alter table public.workflow_cards add constraint workflow_cards_stage_check
  check (stage in ('maybe', 'cold', 'warm', 'booked', 'proposal_sent', 'job_won', 'closed'));
alter table public.workflow_cards add constraint workflow_cards_read_step_check
  check (read_step is null or read_step in ('sort', 'first_text', 'maybe_reply', 'lead_replies', 'follow_up', 'after_call'));

-- What happened before the trail, as one-line history.
insert into public.workflow_trail (org_id, card_id, at, step, check_key, actor, actor_id, summary)
select e.org_id, e.card_id, e.created_at, 'history', e.kind,
  case when e.kind in ('suggested', 'needs_you') then 'asmaa' when e.actor is not null then 'manager' else 'rule' end,
  e.actor, coalesce(e.summary, initcap(replace(e.kind, '_', ' ')))
from public.workflow_events e
where exists (select 1 from public.workflow_cards w where w.id = e.card_id);

insert into public.workflow_trail (org_id, card_id, step, check_key, actor, summary, to_stage)
select w.org_id, w.id, 'history', 'rebuilt', 'rule', 'Moved to ' || private.workflow_stage_name(w.stage) || ' when the board was rebuilt', w.stage
from public.workflow_cards w;

-- Optional workflow-trail-detail schedule moved to supabase/optional/automation.sql
