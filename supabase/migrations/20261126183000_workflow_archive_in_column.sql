-- Track which column a workflow card was archived from so archived leads stay
-- inside a collapsible "Archived" drawer in their original column (no separate Closed column),
-- and unarchiving restores them directly to that exact column.

alter table public.workflow_cards
  add column if not exists closed_from text;

alter table public.workflow_cards
  drop constraint if exists workflow_cards_closed_from_check;

alter table public.workflow_cards
  add constraint workflow_cards_closed_from_check
  check (closed_from is null or closed_from in ('maybe', 'cold', 'warm', 'booked', 'proposal_sent', 'job_won'));

-- Backfill existing archived/closed cards from their latest trail transition into 'closed'.
update public.workflow_cards w
set closed_from = coalesce(
  (
    select t.from_stage
    from public.workflow_trail t
    where t.card_id = w.id
      and t.to_stage = 'closed'
      and t.from_stage in ('maybe', 'cold', 'warm', 'booked', 'proposal_sent', 'job_won')
    order by t.at desc
    limit 1
  ),
  case when w.lead_id is null then 'maybe' else 'cold' end
)
where w.stage = 'closed' and w.closed_from is null;

create or replace function private.workflow_apply(
  requested_card uuid,
  at_step text,
  matched text,
  line text,
  signal_kind text default null::text,
  move_to text default null::text,
  add_labels jsonb default '[]'::jsonb,
  remove_labels text[] default '{}'::text[],
  next_read text default null::text,
  discard boolean default false,
  reopen boolean default false,
  actor_kind text default 'rule'::text,
  more jsonb default null::jsonb,
  follow_up timestamp with time zone default null::timestamp with time zone,
  clear_follow_up boolean default false,
  seen_at timestamp with time zone default null::timestamp with time zone
)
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
    closed_from = case
      when target = 'closed' then case when previous <> 'closed' then previous else coalesce(w.closed_from, case when w.lead_id is null then 'maybe' else 'cold' end) end
      else null
    end,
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

create or replace function public.workflow_close(
  requested_card uuid,
  requested_reason text default 'dealt_with'::text,
  requested_note text default null::text
)
 returns void
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
  card public.workflow_cards%rowtype;
  reason_key text := coalesce(nullif(btrim(requested_reason), ''), 'dealt_with');
  note text := left(nullif(btrim(requested_note), ''), 200);
begin
  if reason_key not in ('no_reply', 'not_interested', 'outside_area', 'not_a_lead', 'spam', 'dealt_with') then
    raise exception 'Pick why it''s archived.' using errcode = '22023';
  end if;
  select * into card from public.workflow_cards where id = requested_card and org_id = company;
  if not found then
    raise exception 'That card is gone.' using errcode = 'P0002';
  end if;
  if card.stage = 'closed' then
    return;
  end if;
  perform private.workflow_apply(card.id, 'manager', 'closed',
    case when reason_key = 'dealt_with' and note is null then 'Archived'
      else 'Archived: ' || coalesce((select l.name from public.workflow_labels l where l.org_id = company and l.key = 'closed_' || reason_key), reason_key) || coalesce(' (' || note || ')', '') end,
    'manager', move_to => 'closed', actor_kind => 'manager',
    add_labels => jsonb_build_array(jsonb_build_object('key', 'closed_' || reason_key, 'reason', note)));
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
  target_stage text;
begin
  select * into card from public.workflow_cards where id = requested_card and org_id = company;
  if not found then
    raise exception 'That card is gone.' using errcode = 'P0002';
  end if;
  if card.stage <> 'closed' then
    raise exception 'Only an archived card can be unarchived.' using errcode = '22023';
  end if;
  target_stage := case
    when card.closed_from in ('maybe', 'cold', 'warm', 'booked') then card.closed_from
    when card.lead_id is null then 'maybe'
    else 'warm'
  end;
  perform private.workflow_apply(card.id, 'manager', 'reopened',
    'Unarchived: ' || private.workflow_stage_name(target_stage), 'manager',
    move_to => target_stage, reopen => true, next_read => '', actor_kind => 'manager');
end
$function$;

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
        'id', w.id, 'stage', w.stage, 'closedFrom', w.closed_from, 'kind', w.kind, 'leadId', w.lead_id, 'conversationId', w.conversation_id,
        'name', coalesce(nullif(btrim(c.name), ''), nullif(btrim(cv.name), ''), c.phone, cv.handle, 'Unknown'),
        'phone', coalesce(c.phone, cv.handle),
        'address', coalesce(nullif(btrim(d.address), ''), l.address),
        'source', l.source,
        'labels', w.labels,
        'activityAt', w.activity_at,
        'closedAt', w.closed_at,
        'followUpAt', w.follow_up_at, 'flowNodeId', w.flow_node_id,
        'readStep', w.read_step,
        'unansweredSince', private.workflow_unanswered_since(w),
        'snoozed', private.workflow_snoozed(w), 'snoozedUntil', w.snoozed_until,
        'readFailed', (select case when t.check_key = 'failed' then t.summary end from public.workflow_trail t
          where t.card_id = w.id order by t.at desc limit 1),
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
        -- Open cards always; archived cards for 30 days so they remain accessible under each column's Archived drawer.
        and (w.stage in ('maybe', 'cold', 'warm')
          or (w.stage = 'closed' and coalesce(w.closed_at, w.updated_at) > now() - interval '30 days')
          or (w.stage = 'booked' and (w.updated_at > now() - interval '14 days' or exists (
            select 1 from public.appointments a where a.project_id = w.lead_id and a.status = 'scheduled' and a.starts_at > now() - interval '1 day'
          )))
          or (w.stage = 'proposal_sent' and w.updated_at > now() - interval '90 days')
          or (w.stage = 'job_won' and w.updated_at > now() - interval '30 days'))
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
      'id', card.id, 'stage', card.stage, 'closedFrom', card.closed_from, 'kind', card.kind, 'reason', card.reason,
      'leadId', card.lead_id, 'conversationId', card.conversation_id, 'contactId', person,
      'labels', card.labels, 'readStep', card.read_step, 'closedAt', card.closed_at,
      'name', coalesce(nullif(btrim(c.name), ''), nullif(btrim(cv.name), '')),
      'phone', coalesce(c.phone, cv.handle), 'email', c.email,
      'address', coalesce(nullif(btrim(d.address), ''), nullif(btrim(deal.address), ''), nullif(btrim(card.address_draft), ''),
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
            'callId', m.call_id, 'call', m.call, 'attachments', m.attachments, 'scheduled', m.scheduled, 'failed', m.failed, 'error', m.error)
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
              (o.sent_at is null and o.status = 'queued' and o.scheduled_for > now()) as scheduled, o.status = 'failed' as failed, nullif(btrim(o.error), '') as error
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
                'summary', cm.call ->> 'summary', 'nextSteps', cm.call ->> 'nextSteps',
                'transcript', cm.call ->> 'transcript')) end,
              coalesce((
                select jsonb_agg(jsonb_build_object('url', a ->> 'url', 'name', a ->> 'name', 'contentType', a ->> 'contentType'))
                from jsonb_array_elements(case when jsonb_typeof(cm.attachments) = 'array' then cm.attachments else '[]'::jsonb end) a
                where nullif(btrim(a ->> 'url'), '') is not null), '[]'::jsonb),
              false, false, null::text
            from public.conversation_messages cm where cm.conversation_id = any(threads)
          ) everything
          order by happened_at desc
          limit 100) m), '[]'::jsonb),
      'trail', coalesce((
        select jsonb_agg(jsonb_build_object('id', t.id, 'at', t.at, 'step', t.step, 'check', t.check_key, 'signal', t.signal,
            'from', t.from_stage, 'to', t.to_stage, 'added', t.labels_added, 'removed', t.labels_removed,
            'actor', t.actor, 'by', (select nullif(btrim(e.full_name), '') from public.employees e where e.id = t.actor_id),
            'summary', t.summary, 'hasDetail', t.detail is not null) order by t.at)
        from public.workflow_trail t where t.card_id = card.id), '[]'::jsonb),
      'createdAt', card.created_at,
      'unansweredSince', private.workflow_unanswered_since(card),
      'snoozed', private.workflow_snoozed(card), 'snoozedUntil', card.snoozed_until,
      'appointments', coalesce((
        select jsonb_agg(jsonb_build_object('startsAt', a.starts_at, 'with', coalesce(nullif(btrim(e.full_name), ''), e.email))
          order by a.starts_at)
        from public.appointments a left join public.employees e on e.id = a.assigned_to
        where a.project_id = any(deal_ids) and a.status = 'scheduled'), '[]'::jsonb),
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
          and (t ->> 'startsAt')::timestamptz > now() and not (t ? 'releasedAt') and not coalesce((t ->> 'dayOnly')::boolean, false)
          and coalesce((t ->> 'sentAt')::timestamptz, other.updated_at) > now() - make_interval(mins => coalesce(settings.hold_minutes, 60))), '[]'::jsonb),
      'followUpAt', card.follow_up_at, 'flowNodeId', card.flow_node_id,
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
