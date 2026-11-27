-- Appointment workflows: a read that failed shows on the card.
--
-- When the background reader can't read a card, the failure goes on the
-- card's trail, but the board kept showing "Asmaa is reading". The board now
-- gets the failure (when it's the card's latest trail line) so the card can
-- say "Asmaa couldn't read it" with the error.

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
        -- Open cards always; a proposal out for 90 days, a job won for 30, the rest for 14.
        and (w.stage in ('maybe', 'cold', 'warm')
          or (w.stage = 'proposal_sent' and w.updated_at > now() - interval '90 days')
          or (w.stage = 'job_won' and w.updated_at > now() - interval '30 days')
          or w.updated_at > now() - interval '14 days')
      order by w.activity_at desc
      limit 300) x), '[]'::jsonb);
end
$function$;
