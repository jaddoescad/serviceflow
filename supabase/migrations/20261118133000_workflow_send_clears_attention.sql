-- Appointment workflows: sending a text is acting on the card.
--
--   * Needs attention comes off when you send a text. If something is still
--     owed, Asmaa flags it again on her next read (when they reply, or at the
--     follow-up).
--   * The follow-up is never earlier than the next weekday morning after the
--     send. Asmaa picks her follow-up time when she writes the text, which can
--     be hours before it's sent: a "10 AM" written at night came due 1h42m
--     after an 8:18 AM send.

create or replace function public.workflow_send_text(requested_card uuid, requested_body text, requested_name text default null::text,
  requested_address text default null::text, requested_email text default null::text, requested_request text default null::text,
  requested_edited boolean default null, requested_auto boolean default false)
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
begin
  select * into card from public.workflow_cards where id = requested_card and org_id = company for update;
  if not found then
    raise exception 'That card is gone.' using errcode = 'P0002';
  end if;
  if card.stage not in ('maybe', 'cold', 'warm') then
    raise exception 'This card is in %: nothing to send from here.', private.workflow_stage_name(card.stage) using errcode = '22023';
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
  card := private.workflow_lead(company, card, requested_name, requested_address, requested_email, requested_request, false);
  sent := case when card.lead_id is not null
    then public.agent_send_text(company, card.lead_id, requested_body)
    else public.agent_text_inquiry(company, card.conversation_id, requested_body) end;
  update public.outbound_messages set created_by = auth.uid() where id = (sent ->> 'messageId')::uuid;
  perform private.workflow_apply(card.id, 'manager', 'sent_text',
    case when on_her_own then 'Asmaa sent the text on her own: waiting on them' else 'Sent the text: waiting on them' end, 'manager',
    add_labels => '[{"key": "waiting_on_them"}]'::jsonb, remove_labels => array['follow_up_due', 'needs_attention'],
    next_read => '', discard => true, actor_kind => case when on_her_own then 'asmaa' else 'manager' end,
    more => jsonb_strip_nulls(jsonb_build_object('messageId', sent ->> 'messageId', 'text', left(requested_body, 1000),
      'step', recommended ->> 'step', 'edited', requested_edited, 'auto', on_her_own)),
    follow_up => greatest(private.workflow_follow_up_time(company, recommended), private.workflow_next_morning(company)));
  return jsonb_build_object('cardId', card.id);
end
$function$;

