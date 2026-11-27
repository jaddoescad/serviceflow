-- Appointment workflows: Flow performance metrics (funnel progress, 5-min call SLA impact,
-- step-level Asmaa accuracy, and close-reason breakdown over a chosen day window).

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
  with cards as (
    select
      c.id,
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
      private.workflow_conversations(c) as conv_ids
    from public.workflow_cards c
    left join public.leads l on l.id = c.lead_id
    where c.org_id = company
      and c.created_at >= since
  ),
  msgs as (
    select
      c.id as card_id,
      cm.direction,
      cm.channel,
      cm.received_at,
      coalesce((cm.call ->> 'answered')::boolean, false) as call_answered
    from cards c
    join public.conversation_messages cm on cm.conversation_id = any(c.conv_ids)
    where cm.org_id = company
  ),
  per_card as (
    select
      c.id,
      c.kind,
      c.stage,
      c.lead_id,
      c.created_at,
      c.closed_at,
      coalesce(nullif(trim(c.lead_address), ''), nullif(trim(c.address_draft), '')) is not null as has_address,
      coalesce(jsonb_array_length(c.offered), 0) > 0 as offered_time,
      c.stage in ('booked', 'proposal_sent', 'job_won') as is_booked,
      exists (
        select 1 from msgs m
        where m.card_id = c.id and m.received_at < c.created_at - interval '2 minutes'
      ) as has_prior,
      (
        select min(m.received_at) from msgs m
        where m.card_id = c.id and m.direction = 'outbound' and m.channel = 'call'
          and m.received_at >= c.created_at - interval '1 minute'
      ) as first_out_call_at,
      (
        select min(m.received_at) from msgs m
        where m.card_id = c.id and m.direction = 'outbound' and m.channel <> 'call'
          and m.received_at >= c.created_at - interval '1 minute'
      ) as first_out_text_at,
      (
        select count(*)::integer from msgs m
        where m.card_id = c.id and m.direction = 'outbound' and m.channel <> 'call'
          and m.received_at >= c.created_at - interval '1 minute'
      ) as out_text_count,
      (
        select m.received_at from msgs m
        where m.card_id = c.id and m.direction = 'outbound' and m.channel <> 'call'
          and m.received_at >= c.created_at - interval '1 minute'
        order by m.received_at asc
        offset 1 limit 1
      ) as second_out_text_at,
      (
        select min(m.received_at) from msgs m
        where m.card_id = c.id and m.direction = 'inbound'
          and m.received_at >= c.created_at
      ) as first_in_after_at,
      (
        select max(m.received_at) from msgs m
        where m.card_id = c.id and m.direction = 'inbound'
          and m.received_at >= c.created_at
      ) as last_in_after_at,
      exists (
        select 1 from public.workflow_trail t
        where t.card_id = c.id and t.to_stage = 'warm'
      ) or c.stage in ('warm', 'booked', 'proposal_sent', 'job_won') as reached_warm,
      exists (
        select 1 from public.workflow_trail t
        where t.card_id = c.id and t.step = 'sort' and t.check_key in ('lead', 'new_project', 'confirmed', 'confirmed_deal', 'confirmed_no_deal')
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
  cold as (
    select
      p.*,
      (p.first_out_call_at is not null and p.first_out_call_at <= p.created_at + interval '5 minutes') as called_5m,
      (p.first_out_call_at is null or p.first_out_call_at > p.created_at + interval '5 minutes')
        and now() >= p.created_at + interval '5 minutes' as missed_5m,
      (p.first_in_after_at is not null or p.reached_warm) as replied,
      (p.out_text_count >= 2) as needed_followup,
      (p.second_out_text_at is not null and p.last_in_after_at is not null and p.last_in_after_at > p.second_out_text_at) as replied_after_followup
    from per_card p
    where p.kind = 'lead' and not p.has_prior
  ),
  maybe as (
    select * from per_card where kind <> 'lead' or has_prior
  ),
  warm as (
    select * from per_card where reached_warm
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
      from per_card
      where stage = 'closed'
      group by coalesce(close_key, 'closed_other')
    ) x
  )
  select jsonb_build_object(
    'days', days,
    'totals', jsonb_build_object(
      'cards', (select count(*)::integer from per_card),
      'booked', (select count(*)::integer from per_card where is_booked),
      'open', (select count(*)::integer from per_card where stage in ('maybe', 'cold', 'warm')),
      'closed', (select count(*)::integer from per_card where stage = 'closed')
    ),
    'cold', jsonb_build_object(
      'entered', (select count(*)::integer from cold),
      'calledWithin5m', (select count(*)::integer from cold where called_5m),
      'missedCallSla', (select count(*)::integer from cold where missed_5m),
      'gotFirstText', (select count(*)::integer from cold where out_text_count >= 1),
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
        select round((percentile_cont(0.5) within group (order by greatest(0, extract(epoch from (first_out_call_at - created_at)) / 60)))::numeric)
        from cold where first_out_call_at is not null
      ),
      'medianFirstTextMin', (
        select round((percentile_cont(0.5) within group (order by greatest(0, extract(epoch from (first_out_text_at - created_at)) / 60)))::numeric)
        from cold where first_out_text_at is not null
      )
    ),
    'maybe', jsonb_build_object(
      'entered', (select count(*)::integer from maybe),
      'sortedLead', (select count(*)::integer from maybe where sorted_lead or lead_id is not null),
      'sortedUnclear', (select count(*)::integer from maybe where sorted_unclear and lead_id is null),
      'createdLead', (select count(*)::integer from maybe where lead_id is not null),
      'booked', (select count(*)::integer from maybe where is_booked),
      'closedNotLead', (select count(*)::integer from maybe where stage = 'closed' and close_key in ('closed_not_a_lead', 'closed_spam'))
    ),
    'warm', jsonb_build_object(
      'entered', (select count(*)::integer from warm),
      'hasAddress', (select count(*)::integer from warm where has_address),
      'offeredTime', (select count(*)::integer from warm where offered_time or is_booked),
      'booked', (select count(*)::integer from warm where is_booked),
      'stillOpen', (select count(*)::integer from warm where stage = 'warm'),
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
