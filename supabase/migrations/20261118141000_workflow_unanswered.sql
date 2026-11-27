-- Appointment workflows: who's waiting on us.
--
-- A card is unanswered when their last text, email, voicemail or missed
-- call came after our last text or call to them (a call they picked up
-- counts as talking to them). A message that only closes the conversation
-- ("ok", "thanks", "sounds good", an emoji) doesn't need a reply. The board
-- shows it on the card and puts those cards on top, oldest first. Closed
-- cards aren't counted.

-- "ok", "thanks", "sounds good", "👍": closes the conversation, nothing to answer.
create or replace function private.workflow_just_thanks(body text, attachments jsonb)
 returns boolean
 language sql
 immutable
 set search_path to ''
as $function$
  select coalesce(jsonb_array_length(case when jsonb_typeof(attachments) = 'array' then attachments end), 0) = 0
    and nullif(btrim(body), '') is not null
    and char_length(btrim(body)) <= 40
    and (btrim(body) !~ '[[:alnum:]]'
      or lower(btrim(body)) ~ '^(ok|okay|k|kk|ok thanks?|okay thanks?|ok thank you|okay,? thank you|thanks?|thank you|thanks so much|thank you so much|thanks a lot|ty|sounds good|sounds great|perfect|great|cool|awesome|got it|will do|that''s kind|you too|have a good (one|day|night))[[:space:][:punct:]]*[^[:alnum:]]*$')
$function$;

create or replace function private.workflow_unanswered_since(card public.workflow_cards)
 returns timestamptz
 language sql
 stable security definer
 set search_path to ''
as $function$
  with convs as (select private.workflow_conversations(card) as ids),
  theirs as (
    select max(m.received_at) as at from public.conversation_messages m, convs
    where m.conversation_id = any(convs.ids) and m.direction = 'inbound'
      and (m.channel <> 'call' or not coalesce((m.call ->> 'answered')::boolean, false))
      and not private.workflow_just_thanks(m.body, m.attachments)
  ),
  ours as (
    select greatest(
      (select max(m.received_at) from public.conversation_messages m, convs
        where m.conversation_id = any(convs.ids)
          and (m.direction = 'outbound' or (m.channel = 'call' and coalesce((m.call ->> 'answered')::boolean, false)))),
      (select max(coalesce(o.sent_at, o.created_at)) from public.outbound_messages o, convs
        where o.org_id = card.org_id and o.channel = 'sms' and coalesce(o.status, '') not in ('failed', 'cancelled', 'canceled')
          and coalesce(o.sent_at, o.created_at) <= now()
          and (o.conversation_id = any(convs.ids) or (card.lead_id is not null and o.record_id = card.lead_id)))) as at
  )
  select case when card.stage <> 'closed' and theirs.at is not null and theirs.at > coalesce(ours.at, '-infinity'::timestamptz)
    then theirs.at end
  from theirs, ours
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
        'unansweredSince', private.workflow_unanswered_since(w),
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
