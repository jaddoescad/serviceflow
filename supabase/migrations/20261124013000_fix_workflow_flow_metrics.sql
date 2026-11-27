-- Fix Flow performance metrics:
-- 1. Include public.outbound_messages (status = 'sent') alongside conversation_messages so
--    ServiceFlow-sent texts are counted in first-text rate, median first text, and follow-ups.
-- 2. Use lead captured_at as arrival time for kind='lead' cards (matching workflow_unanswered_since)
--    so backfilled/synced deals aren't pulled into the wrong date window or misclassified as prior.
-- 3. Exclude pipeline-synced / pre-existing deals (land_deal, DripJobs initial placement, and
--    pre-existing active jobs/proposals attached during the board rebuild) that never entered the
--    Cold/Maybe intake funnel.
-- 4. Keep kind='lead' cards in Cold (instead of dumping returning-customer or backfilled leads into Maybe).
-- 5. Count follow-ups only as outbound texts sent >= 30m after the first text and BEFORE the lead's
--    first inbound reply (instead of counting normal Warm back-and-forth conversations).
-- 6. Fix Warm funnel: only count cards that actually reached Warm, don't fabricate offeredTime from
--    is_booked, and ensure Booked + Still open + Closed = Reached Warm.
-- 7. Expose totals.realLeads and cold.calledCount for clearer KPI denominators.

create or replace function public.workflow_flow_metrics(requested_days integer default 30)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
  days integer := greatest(1, least(coalesce(requested_days, 30), 365));
  since timestamptz := now() - make_interval(days => days);
  result jsonb;
begin
  with cards_raw as (
    select
      c.id,
      c.org_id,
      c.kind,
      c.stage,
      c.lead_id,
      c.conversation_id,
      c.created_at,
      c.closed_at,
      c.offered,
      c.labels,
      c.address_draft,
      l.address as lead_address,
      l.source as lead_source,
      coalesce(l.contact_id, cv.contact_id) as person_id,
      case when c.kind = 'lead' then coalesce(l.captured_at, c.created_at) else c.created_at end as arrived_at,
      private.workflow_conversations(c) as conv_ids,
      (select t.step from public.workflow_trail t where t.card_id = c.id order by t.at asc limit 1) as first_step,
      (select t.check_key from public.workflow_trail t where t.card_id = c.id order by t.at asc limit 1) as first_check,
      (select t.to_stage from public.workflow_trail t where t.card_id = c.id and t.step = 'history' and t.check_key = 'rebuilt' limit 1) as rebuilt_stage,
      exists (
        select 1 from public.workflow_trail t
        where t.card_id = c.id and t.step = 'sort' and t.check_key = 'existing_work'
      ) as sorted_existing_work
    from public.workflow_cards c
    left join public.leads l on l.id = c.lead_id
    left join public.conversations cv on cv.id = c.conversation_id
    where c.org_id = company
  ),
  cards as (
    select *
    from cards_raw
    where arrived_at >= since
      and coalesce(first_step, '') <> 'land_deal'
      and not (first_step = 'manager' and first_check = 'dripjobs')
      and not (
        first_step = 'history'
        and kind <> 'lead'
        and rebuilt_stage in ('job_won', 'proposal_sent', 'booked')
      )
      and not (
        kind <> 'lead'
        and sorted_existing_work
        and stage in ('proposal_sent', 'job_won')
      )
  ),
  msgs as (
    select
      c.id as card_id,
      cm.direction,
      cm.channel,
      cm.received_at as at
    from cards c
    join public.conversation_messages cm on cm.conversation_id = any(c.conv_ids)
    where cm.org_id = company
    union all
    select
      c.id as card_id,
      'outbound' as direction,
      o.channel,
      coalesce(o.sent_at, o.created_at) as at
    from cards c
    join public.outbound_messages o
      on o.org_id = company
      and o.status = 'sent'
      and (o.conversation_id = any(c.conv_ids) or (c.person_id is not null and o.contact_id = c.person_id))
      and (
        o.provider_message_id is null
        or not exists (
          select 1 from public.conversation_messages cm
          where cm.org_id = company and cm.provider_message_id = o.provider_message_id
        )
      )
  ),
  per_card as (
    select
      c.id,
      c.kind,
      c.stage,
      c.lead_id,
      c.arrived_at,
      c.closed_at,
      coalesce(
        nullif(trim(c.lead_address), ''),
        nullif(trim(c.address_draft), ''),
        (
          select nullif(trim(l2.address), '')
          from public.leads l2
          where c.person_id is not null
            and l2.org_id = company
            and l2.contact_id = c.person_id
            and nullif(trim(l2.address), '') is not null
          order by l2.created_at desc
          limit 1
        )
      ) is not null as has_address,
      coalesce(jsonb_array_length(c.offered), 0) > 0 as offered_time,
      c.stage in ('booked', 'proposal_sent', 'job_won') as is_booked,
      (
        select min(t.at)
        from public.workflow_trail t
        where t.card_id = c.id
          and (
            t.to_stage in ('booked', 'proposal_sent', 'job_won')
            or (t.step = 'history' and t.check_key = 'booked')
          )
      ) as booked_at,
      (
        select min(m.at) from msgs m
        where m.card_id = c.id and m.direction = 'outbound' and m.channel = 'call'
          and m.at >= c.arrived_at - interval '1 minute'
      ) as first_out_call_at,
      (
        select min(m.at) from msgs m
        where m.card_id = c.id and m.direction = 'outbound' and m.channel <> 'call'
          and m.at >= c.arrived_at - interval '1 minute'
      ) as first_out_text_at,
      (
        select min(m.at) from msgs m
        where m.card_id = c.id and m.direction = 'inbound'
          and m.at >= c.arrived_at
      ) as first_in_after_at,
      (
        select max(m.at) from msgs m
        where m.card_id = c.id and m.direction = 'inbound'
          and m.at >= c.arrived_at
      ) as last_in_after_at,
      exists (
        select 1 from public.workflow_trail t
        where t.card_id = c.id and t.to_stage = 'warm'
      ) or c.stage = 'warm' as trail_warm,
      exists (
        select 1 from public.workflow_trail t
        where t.card_id = c.id and t.step = 'sort'
          and t.check_key in ('lead', 'new_project', 'confirmed', 'confirmed_deal', 'confirmed_no_deal')
      ) as sorted_lead,
      exists (
        select 1 from public.workflow_trail t
        where t.card_id = c.id and t.step = 'sort' and t.check_key = 'unclear'
      ) as sorted_unclear,
      (
        select l ->> 'key' from jsonb_array_elements(coalesce(c.labels, '[]'::jsonb)) l
        where l ->> 'key' like 'closed\_%'
        limit 1
      ) as close_key
    from cards c
  ),
  enriched as (
    select
      p.*,
      (
        select min(m.at) from msgs m
        where m.card_id = p.id
          and m.direction = 'outbound' and m.channel <> 'call'
          and p.first_out_text_at is not null
          and m.at >= p.first_out_text_at + interval '30 minutes'
          and (p.first_in_after_at is null or m.at < p.first_in_after_at)
          and (p.booked_at is null or m.at < p.booked_at)
      ) as first_followup_text_at,
      (
        p.trail_warm
        or (p.is_booked and p.first_in_after_at is not null)
      ) as reached_warm
    from per_card p
  ),
  cold as (
    select
      e.*,
      (e.first_out_call_at is not null and e.first_out_call_at <= e.arrived_at + interval '5 minutes') as called_5m,
      (e.first_out_call_at is null or e.first_out_call_at > e.arrived_at + interval '5 minutes')
        and now() >= e.arrived_at + interval '5 minutes' as missed_5m,
      (
        e.first_out_text_at is not null
        and (e.booked_at is null or e.first_out_text_at <= e.booked_at + interval '5 minutes')
      ) as got_first_text,
      (e.first_in_after_at is not null or e.trail_warm) as replied,
      (e.first_followup_text_at is not null) as needed_followup,
      (
        e.first_followup_text_at is not null
        and e.last_in_after_at is not null
        and e.last_in_after_at > e.first_followup_text_at
      ) as replied_after_followup
    from enriched e
    where e.kind = 'lead'
  ),
  maybe as (
    select * from enriched where kind <> 'lead'
  ),
  warm as (
    select * from enriched where reached_warm
  ),
  t as (
    select * from public.workflow_trail
    where org_id = company and at >= since and step <> 'history'
  ),
  sent as (
    select
      t.detail ->> 'step' as for_step,
      coalesce((t.detail ->> 'auto')::boolean, false) as auto,
      coalesce((t.detail ->> 'edited')::boolean, false) as edited
    from t
    where t.check_key = 'sent_text'
  ),
  steps as (
    select jsonb_agg(jsonb_build_object(
      'step', s.step,
      'written', (select count(*)::integer from t where t.step = s.step and t.check_key = 'text' and t.actor = 'asmaa'),
      'sent', (select count(*)::integer from sent where sent.for_step = s.step),
      'asWritten', (select count(*)::integer from sent where sent.for_step = s.step and not sent.edited),
      'edited', (select count(*)::integer from sent where sent.for_step = s.step and sent.edited),
      'auto', (select count(*)::integer from sent where sent.for_step = s.step and sent.auto)
    ) order by s.ord) as arr
    from (values
      ('first_text', 1),
      ('follow_up', 2),
      ('lead_replies', 3),
      ('maybe_reply', 4),
      ('after_call', 5)
    ) as s(step, ord)
  ),
  closes as (
    select coalesce(jsonb_agg(jsonb_build_object('key', x.k, 'count', x.cnt) order by x.cnt desc), '[]'::jsonb) as arr
    from (
      select coalesce(close_key, 'closed_other') as k, count(*)::integer as cnt
      from enriched
      where stage = 'closed'
      group by coalesce(close_key, 'closed_other')
    ) x
  )
  select jsonb_build_object(
    'days', days,
    'totals', jsonb_build_object(
      'cards', (select count(*)::integer from enriched),
      'realLeads', (select count(*)::integer from enriched where kind = 'lead' or sorted_lead or lead_id is not null or is_booked),
      'booked', (select count(*)::integer from enriched where is_booked),
      'open', (select count(*)::integer from enriched where stage in ('maybe', 'cold', 'warm')),
      'closed', (select count(*)::integer from enriched where stage = 'closed')
    ),
    'cold', jsonb_build_object(
      'entered', (select count(*)::integer from cold),
      'calledCount', (select count(*)::integer from cold where first_out_call_at is not null),
      'calledWithin5m', (select count(*)::integer from cold where called_5m),
      'missedCallSla', (select count(*)::integer from cold where missed_5m),
      'gotFirstText', (select count(*)::integer from cold where got_first_text),
      'replied', (select count(*)::integer from cold where replied),
      'neededFollowUp', (select count(*)::integer from cold where needed_followup),
      'repliedAfterFollowUp', (select count(*)::integer from cold where replied_after_followup),
      'booked', (select count(*)::integer from cold where is_booked),
      'closedNoReply', (select count(*)::integer from cold where stage = 'closed' and close_key = 'closed_no_reply'),
      'called5mReplied', (select count(*)::integer from cold where called_5m and replied),
      'called5mBooked', (select count(*)::integer from cold where called_5m and is_booked),
      'missed5mReplied', (select count(*)::integer from cold where missed_5m and replied),
      'missed5mBooked', (select count(*)::integer from cold where missed_5m and is_booked),
      'medianFirstCallMin', (
        select round((percentile_cont(0.5) within group (order by greatest(0, extract(epoch from (first_out_call_at - arrived_at)) / 60)))::numeric)
        from cold where first_out_call_at is not null
      ),
      'medianFirstTextMin', (
        select round((percentile_cont(0.5) within group (order by greatest(0, extract(epoch from (first_out_text_at - arrived_at)) / 60)))::numeric)
        from cold where got_first_text
      )
    ),
    'maybe', jsonb_build_object(
      'entered', (select count(*)::integer from maybe),
      'sortedLead', (select count(*)::integer from maybe where sorted_lead or lead_id is not null),
      'sortedUnclear', (select count(*)::integer from maybe where sorted_unclear and lead_id is null and stage = 'maybe'),
      'createdLead', (select count(*)::integer from maybe where lead_id is not null),
      'booked', (select count(*)::integer from maybe where is_booked),
      'closedNotLead', (select count(*)::integer from maybe where stage = 'closed' and close_key in ('closed_not_a_lead', 'closed_spam'))
    ),
    'warm', jsonb_build_object(
      'entered', (select count(*)::integer from warm),
      'hasAddress', (select count(*)::integer from warm where has_address),
      'offeredTime', (select count(*)::integer from warm where offered_time),
      'booked', (select count(*)::integer from warm where is_booked),
      'stillOpen', (select count(*)::integer from warm where stage in ('warm', 'maybe', 'cold')),
      'closed', (select count(*)::integer from warm where stage = 'closed')
    ),
    'steps', (select arr from steps),
    'closes', (select arr from closes)
  )
  into result;

  return result;
end
$function$;

grant execute on function public.workflow_flow_metrics(integer) to authenticated, service_role;
