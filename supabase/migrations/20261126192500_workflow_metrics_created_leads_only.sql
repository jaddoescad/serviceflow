-- Exclude uncreated Maybe leads (lead_id is null) from workflow metrics so
-- nothing counts in Metrics until a real lead is created.

CREATE OR REPLACE FUNCTION public.workflow_day_metrics(requested_day date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := public.booking_staff_org();
  zone text := coalesce((select timezone from public.organizations where id = company), 'America/Toronto');
  today_local date := (now() at time zone zone)::date;
  target_day date := least(coalesce(requested_day, today_local), today_local);
  day_start timestamptz := (target_day::timestamp at time zone zone);
  day_end timestamptz := ((target_day + 1)::timestamp at time zone zone);
  is_today boolean := (target_day = today_local);
  result jsonb;
begin
  with day_trail as (
    select
      t.id,
      t.card_id,
      t.at,
      t.step,
      t.check_key,
      t.from_stage,
      t.to_stage,
      t.actor,
      t.summary,
      t.detail
    from public.workflow_trail t
    where t.org_id = company
      and t.at >= day_start
      and t.at < day_end
  ),
  day_cm_raw as (
    select
      cm.id,
      cm.conversation_id,
      cv.contact_id,
      cm.direction,
      cm.channel,
      cm.received_at as at,
      coalesce((cm.call ->> 'answered')::boolean, false) as call_answered,
      cm.provider_message_id
    from public.conversation_messages cm
    join public.conversations cv on cv.id = cm.conversation_id
    where cm.org_id = company
      and cm.received_at >= day_start
      and cm.received_at < day_end
  ),
  day_om_raw as (
    select
      o.id,
      o.conversation_id,
      o.contact_id,
      o.channel,
      coalesce(o.sent_at, o.created_at) as at
    from public.outbound_messages o
    where o.org_id = company
      and o.status = 'sent'
      and coalesce(o.sent_at, o.created_at) >= day_start
      and coalesce(o.sent_at, o.created_at) < day_end
      and (
        o.provider_message_id is null
        or not exists (
          select 1 from public.conversation_messages cm
          where cm.org_id = company and cm.provider_message_id = o.provider_message_id
        )
      )
  ),
  candidate_card_ids as (
    -- Cards that arrived on target_day
    select c.id
    from public.workflow_cards c
    left join public.leads l on l.id = c.lead_id
    where c.org_id = company
      and (case when c.kind = 'lead' then coalesce(l.captured_at, c.created_at) else c.created_at end) >= day_start
      and (case when c.kind = 'lead' then coalesce(l.captured_at, c.created_at) else c.created_at end) < day_end
    union
    -- Cards with trail activity on target_day
    select distinct dt.card_id
    from day_trail dt
    where dt.card_id is not null
    union
    -- Cards closed on target_day
    select c.id
    from public.workflow_cards c
    where c.org_id = company
      and c.stage = 'closed'
      and c.closed_at >= day_start
      and c.closed_at < day_end
    union
    -- Cards whose conversation/contact had a message on target_day
    select c.id
    from public.workflow_cards c
    left join public.leads l on l.id = c.lead_id
    left join public.conversations cv on cv.id = c.conversation_id
    where c.org_id = company
      and (
        c.conversation_id in (select conversation_id from day_cm_raw where conversation_id is not null)
        or coalesce(l.contact_id, cv.contact_id) in (select contact_id from day_cm_raw where contact_id is not null)
        or c.conversation_id in (select conversation_id from day_om_raw where conversation_id is not null)
        or coalesce(l.contact_id, cv.contact_id) in (select contact_id from day_om_raw where contact_id is not null)
      )
    union
    -- Cards that offered times on target_day
    select c.id
    from public.workflow_cards c
    where c.org_id = company
      and jsonb_typeof(c.offered) = 'array'
      and jsonb_array_length(c.offered) > 0
      and exists (
        select 1
        from jsonb_array_elements(c.offered) o
        where nullif(o ->> 'sentAt', '') is not null
          and (o ->> 'sentAt')::timestamptz >= day_start
          and (o ->> 'sentAt')::timestamptz < day_end
      )
  ),
  cards_enriched as (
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
      l.source as lead_source,
      coalesce(l.contact_id, cv.contact_id) as person_id,
      coalesce(nullif(btrim(ct.name), ''), nullif(btrim(cv.name), ''), ct.phone, cv.handle, 'Unknown') as name,
      case when c.kind = 'lead' then coalesce(l.captured_at, c.created_at) else c.created_at end as arrived_at,
      private.workflow_conversations(c) as conv_ids,
      (select t.step from public.workflow_trail t where t.card_id = c.id order by t.at asc limit 1) as first_step,
      (select t.check_key from public.workflow_trail t where t.card_id = c.id order by t.at asc limit 1) as first_check,
      (select t.to_stage from public.workflow_trail t where t.card_id = c.id and t.step = 'history' and t.check_key = 'rebuilt' limit 1) as rebuilt_stage,
      exists (
        select 1 from public.workflow_trail t
        where t.card_id = c.id and t.step = 'sort' and t.check_key = 'existing_work'
      ) as sorted_existing_work,
      (
        select lb ->> 'key' from jsonb_array_elements(coalesce(c.labels, '[]'::jsonb)) lb
        where lb ->> 'key' like 'closed\_%'
        limit 1
      ) as close_key
    from candidate_card_ids ids
    join public.workflow_cards c on c.id = ids.id
    left join public.leads l on l.id = c.lead_id
    left join public.conversations cv on cv.id = c.conversation_id
    left join public.contacts ct on ct.id = coalesce(l.contact_id, cv.contact_id)
  ),
  cards as (
    select *
    from cards_enriched
    where lead_id is not null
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
  arrived_today as (
    select *
    from cards
    where arrived_at >= day_start and arrived_at < day_end
  ),
  -- All messages for today's form leads (not capped at day_end so late-night SLA calls still count)
  today_lead_msgs as (
    select
      c.id as card_id,
      cm.direction,
      cm.channel,
      cm.received_at as at
    from arrived_today c
    join public.conversation_messages cm on cm.conversation_id = any(c.conv_ids)
    where c.kind = 'lead'
      and cm.org_id = company
      and cm.received_at >= c.arrived_at - interval '1 minute'
    union all
    select
      c.id as card_id,
      'outbound' as direction,
      o.channel,
      coalesce(o.sent_at, o.created_at) as at
    from arrived_today c
    join public.outbound_messages o
      on o.org_id = company
      and o.status = 'sent'
      and (o.conversation_id = any(c.conv_ids) or (c.person_id is not null and o.contact_id = c.person_id))
      and coalesce(o.sent_at, o.created_at) >= c.arrived_at - interval '1 minute'
      and (
        o.provider_message_id is null
        or not exists (
          select 1 from public.conversation_messages cm
          where cm.org_id = company and cm.provider_message_id = o.provider_message_id
        )
      )
    where c.kind = 'lead'
  ),
  today_form_leads as (
    select
      c.id as card_id,
      c.name,
      c.lead_source as source,
      c.arrived_at,
      c.stage,
      (
        select min(m.at) from today_lead_msgs m
        where m.card_id = c.id and m.direction = 'outbound' and m.channel = 'call'
      ) as first_out_call_at,
      (
        select min(m.at) from today_lead_msgs m
        where m.card_id = c.id and m.direction = 'outbound' and m.channel <> 'call'
      ) as first_out_text_at
    from arrived_today c
    where c.kind = 'lead'
  ),
  today_form_leads_eval as (
    select
      f.*,
      (f.first_out_call_at is not null and f.first_out_call_at <= f.arrived_at + interval '5 minutes') as called_5m,
      (f.first_out_call_at is null or f.first_out_call_at > f.arrived_at + interval '5 minutes')
        and now() >= f.arrived_at + interval '5 minutes' as missed_5m,
      case
        when f.first_out_call_at is not null
        then round(greatest(0, extract(epoch from (f.first_out_call_at - f.arrived_at)) / 60))::integer
      end as call_minutes,
      case
        when f.first_out_text_at is not null
        then round(greatest(0, extract(epoch from (f.first_out_text_at - f.arrived_at)) / 60))::integer
      end as text_minutes
    from today_form_leads f
  ),
  -- Booked on target_day (across all workflow cards, including leads from earlier days)
  booked_today as (
    select distinct on (c.id)
      c.id as card_id,
      c.name,
      c.lead_source as source,
      c.lead_id,
      dt.at as booked_at,
      nullif(btrim(regexp_replace(coalesce(dt.summary, ''), ':\s*Booked$', '')), '') as summary,
      (c.arrived_at >= day_start and c.arrived_at < day_end) as from_today
    from day_trail dt
    join cards c on c.id = dt.card_id
    where (
      dt.to_stage = 'booked'
      or (dt.step = 'history' and dt.check_key = 'booked')
    )
      and not (dt.step = 'history' and dt.check_key = 'rebuilt')
      and dt.step <> 'land_deal'
    order by c.id, dt.at desc
  ),
  -- Replied on target_day (moved to warm or sent an inbound message after arrival)
  replied_today_ids as (
    select distinct dt.card_id
    from day_trail dt
    join cards c on c.id = dt.card_id
    where dt.to_stage = 'warm'
      and dt.step <> 'history'
    union
    select distinct c.id as card_id
    from cards c
    join day_cm_raw m
      on m.direction = 'inbound'
      and m.conversation_id = any(c.conv_ids)
      and (
        (c.kind = 'lead' and m.at >= c.arrived_at)
        or (c.kind <> 'lead' and m.at >= c.arrived_at + interval '1 minute')
      )
  ),
  -- Closed on target_day
  closed_today as (
    select
      c.id as card_id,
      c.name,
      coalesce(c.close_key, 'closed_other') as close_key,
      c.closed_at
    from cards c
    where c.stage = 'closed'
      and c.closed_at >= day_start
      and c.closed_at < day_end
  ),
  closes_agg as (
    select coalesce(jsonb_agg(jsonb_build_object('key', x.k, 'count', x.cnt) order by x.cnt desc), '[]'::jsonb) as arr
    from (
      select close_key as k, count(*)::integer as cnt
      from closed_today
      group by close_key
    ) x
  ),
  -- Deduplicated outreach on target_day tied to workflow cards
  workflow_day_calls as (
    select distinct on (m.id)
      m.id,
      m.call_answered
    from day_cm_raw m
    join cards c on m.conversation_id = any(c.conv_ids)
    where m.direction = 'outbound' and m.channel = 'call'
  ),
  workflow_day_texts as (
    select distinct m.id as msg_id
    from day_cm_raw m
    join cards c on m.conversation_id = any(c.conv_ids)
    where m.direction = 'outbound' and m.channel <> 'call'
    union
    select distinct o.id as msg_id
    from day_om_raw o
    join cards c on (o.conversation_id = any(c.conv_ids) or (c.person_id is not null and o.contact_id = c.person_id))
  ),
  sent_today as (
    select
      dt.detail ->> 'step' as for_step,
      coalesce((dt.detail ->> 'auto')::boolean, false) as auto,
      coalesce((dt.detail ->> 'edited')::boolean, false) as edited
    from day_trail dt
    where dt.step <> 'history'
      and dt.check_key = 'sent_text'
  ),
  times_offered_today as (
    select count(distinct c.id)::integer as cnt
    from cards c
    where jsonb_typeof(c.offered) = 'array'
      and jsonb_array_length(c.offered) > 0
      and exists (
        select 1
        from jsonb_array_elements(c.offered) o
        where nullif(o ->> 'sentAt', '') is not null
          and (o ->> 'sentAt')::timestamptz >= day_start
          and (o ->> 'sentAt')::timestamptz < day_end
      )
  ),
  -- Live open board standing (right now)
  open_now as (
    select
      w.id as card_id,
      w.stage,
      w.kind,
      w.labels,
      coalesce(nullif(btrim(ct.name), ''), nullif(btrim(cv.name), ''), ct.phone, cv.handle, 'Unknown') as name,
      private.workflow_unanswered_since(w) as waiting_since,
      private.workflow_snoozed(w) as is_snoozed
    from public.workflow_cards w
    left join public.leads l on l.id = w.lead_id
    left join public.conversations cv on cv.id = w.conversation_id
    left join public.contacts ct on ct.id = coalesce(l.contact_id, cv.contact_id)
    where w.org_id = company
      and w.stage in ('maybe', 'cold', 'warm')
  ),
  waiting_now as (
    select
      o.card_id,
      o.name,
      o.stage,
      o.kind,
      o.waiting_since,
      case
        when exists (select 1 from jsonb_array_elements(o.labels) lb where lb ->> 'key' = 'needs_attention') then 'needs_attention'
        when exists (select 1 from jsonb_array_elements(o.labels) lb where lb ->> 'key' = 'ready_to_book') then 'ready_to_book'
        when o.kind = 'lead' and o.stage = 'cold'
          and not exists (select 1 from jsonb_array_elements(o.labels) lb where lb ->> 'key' in ('waiting_on_them', 'follow_up_due'))
        then 'new_lead'
        else 'waiting'
      end as status
    from open_now o
    where not o.is_snoozed
      and o.waiting_since is not null
  )
  select jsonb_build_object(
    'day', to_char(target_day, 'YYYY-MM-DD'),
    'timezone', zone,
    'isToday', is_today,
    'intake', jsonb_build_object(
      'total', (select count(*)::integer from arrived_today),
      'formLeads', (select count(*)::integer from arrived_today where kind = 'lead'),
      'maybe', (select count(*)::integer from arrived_today where kind <> 'lead'),
      'missedCalls', (select count(*)::integer from arrived_today where kind = 'missed_call'),
      'voicemails', (select count(*)::integer from arrived_today where kind = 'voicemail'),
      'texts', (select count(*)::integer from arrived_today where kind = 'text'),
      'calls', (select count(*)::integer from arrived_today where kind = 'call'),
      'emails', (select count(*)::integer from arrived_today where kind = 'email')
    ),
    'outcomes', jsonb_build_object(
      'booked', (select count(*)::integer from booked_today),
      'bookedFromToday', (select count(*)::integer from booked_today where from_today),
      'bookedFromEarlier', (select count(*)::integer from booked_today where not from_today),
      'replied', (select count(*)::integer from replied_today_ids),
      'closed', (select count(*)::integer from closed_today)
    ),
    'sla', jsonb_build_object(
      'formLeads', (select count(*)::integer from today_form_leads_eval),
      'calledCount', (select count(*)::integer from today_form_leads_eval where first_out_call_at is not null),
      'calledWithin5m', (select count(*)::integer from today_form_leads_eval where called_5m),
      'missedCallSla', (select count(*)::integer from today_form_leads_eval where missed_5m),
      'pendingCallSla', (select count(*)::integer from today_form_leads_eval where not called_5m and not missed_5m),
      'gotFirstText', (select count(*)::integer from today_form_leads_eval where first_out_text_at is not null),
      'medianFirstCallMin', (
        select round((percentile_cont(0.5) within group (order by call_minutes))::numeric)
        from today_form_leads_eval where call_minutes is not null
      ),
      'medianFirstTextMin', (
        select round((percentile_cont(0.5) within group (order by text_minutes))::numeric)
        from today_form_leads_eval where text_minutes is not null
      )
    ),
    'activity', jsonb_build_object(
      'outboundCalls', (select count(*)::integer from workflow_day_calls),
      'outboundCallsAnswered', (select count(*)::integer from workflow_day_calls where call_answered),
      'textsSent', (select count(*)::integer from workflow_day_texts),
      'asmaaWritten', (select count(*)::integer from day_trail where step <> 'history' and actor = 'asmaa' and check_key = 'text'),
      'asmaaSent', (select count(*)::integer from sent_today),
      'asmaaAsWritten', (select count(*)::integer from sent_today where not edited),
      'asmaaEdited', (select count(*)::integer from sent_today where edited),
      'asmaaAuto', (select count(*)::integer from sent_today where auto),
      'followUpsSent', (select count(*)::integer from sent_today where for_step = 'follow_up'),
      'timesOffered', (select cnt from times_offered_today)
    ),
    'closes', (select arr from closes_agg),
    'bookedItems', coalesce((
      select jsonb_agg(jsonb_build_object(
        'cardId', b.card_id,
        'name', b.name,
        'source', b.source,
        'bookedAt', b.booked_at,
        'summary', b.summary,
        'fromToday', b.from_today,
        'appointment', (
          select jsonb_build_object(
            'startsAt', a.starts_at,
            'with', coalesce(nullif(btrim(e.full_name), ''), e.email)
          )
          from public.appointments a
          left join public.employees e on e.id = a.assigned_to
          where a.project_id = b.lead_id and a.status in ('scheduled', 'completed')
          order by a.starts_at desc
          limit 1
        )
      ) order by b.booked_at desc)
      from (select * from booked_today order by booked_at desc limit 20) b
    ), '[]'::jsonb),
    'formLeadItems', coalesce((
      select jsonb_agg(jsonb_build_object(
        'cardId', f.card_id,
        'name', f.name,
        'source', f.source,
        'arrivedAt', f.arrived_at,
        'stage', f.stage,
        'slaStatus', case when f.called_5m then 'hit' when f.missed_5m then 'missed' else 'pending' end,
        'callMinutes', f.call_minutes,
        'textMinutes', f.text_minutes
      ) order by f.arrived_at desc)
      from (select * from today_form_leads_eval order by arrived_at desc limit 20) f
    ), '[]'::jsonb),
    'closedItems', coalesce((
      select jsonb_agg(jsonb_build_object(
        'cardId', cl.card_id,
        'name', cl.name,
        'closeKey', cl.close_key,
        'closedAt', cl.closed_at
      ) order by cl.closed_at desc)
      from (select * from closed_today order by closed_at desc limit 15) cl
    ), '[]'::jsonb),
    'live', jsonb_build_object(
      'waitingForReply', (select count(*)::integer from waiting_now),
      'readyToBook', (select count(*)::integer from open_now where not is_snoozed and exists (select 1 from jsonb_array_elements(labels) lb where lb ->> 'key' = 'ready_to_book')),
      'needsAttention', (select count(*)::integer from open_now where not is_snoozed and exists (select 1 from jsonb_array_elements(labels) lb where lb ->> 'key' = 'needs_attention')),
      'followUpDue', (select count(*)::integer from open_now where not is_snoozed and exists (select 1 from jsonb_array_elements(labels) lb where lb ->> 'key' = 'follow_up_due')),
      'waitingCards', coalesce((
        select jsonb_agg(jsonb_build_object(
          'cardId', w.card_id,
          'name', w.name,
          'stage', w.stage,
          'waitingSince', w.waiting_since,
          'kind', w.kind,
          'status', w.status
        ) order by w.waiting_since asc)
        from (select * from waiting_now order by waiting_since asc limit 12) w
      ), '[]'::jsonb)
    )
  )
  into result;

  return result;
end
$function$
;

CREATE OR REPLACE FUNCTION public.workflow_flow_metrics(requested_days integer DEFAULT 30)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
    where lead_id is not null
      and arrived_at >= since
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
      'realLeads', (select count(*)::integer from enriched where lead_id is not null),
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
$function$
;
