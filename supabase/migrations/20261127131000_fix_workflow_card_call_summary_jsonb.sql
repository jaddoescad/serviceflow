-- Fix JSONB operator in public.workflow_card: extract call summary and nextSteps as JSONB arrays (->) instead of stringified text (->>).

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
                'summary', cm.call -> 'summary', 'nextSteps', cm.call -> 'nextSteps',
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
