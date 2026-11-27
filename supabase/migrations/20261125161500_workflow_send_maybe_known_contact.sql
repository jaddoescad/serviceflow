-- Allow replying via SMS to Maybe lead cards whose conversation belongs to an existing contact
-- (contact_id IS NOT NULL, lead_id IS NULL) without failing private.agent_inquiry's unknown-number check.

create or replace function private.workflow_send_conversation_sms(
  company uuid,
  requested_conversation uuid,
  requested_body text
)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare
  conversation public.conversations%rowtype;
  zone text := coalesce((select timezone from public.organizations where id = company), 'America/Toronto');
  local_hour integer := extract(hour from now() at time zone zone);
  phone text;
  last_text text;
  message_id uuid := extensions.gen_random_uuid();
begin
  if nullif(btrim(requested_body), '') is null or char_length(requested_body) > 1000 then
    raise exception 'Write a text of up to 1000 characters.' using errcode = '22023';
  end if;

  select * into conversation
  from public.conversations
  where id = requested_conversation and org_id = company;
  if not found then
    raise exception 'No conversation with that id.' using errcode = 'P0002';
  end if;

  phone := coalesce(
    case when conversation.handle is not null and conversation.handle not like '%@%' then nullif(btrim(conversation.handle), '') end,
    (select nullif(btrim(c.phone), '') from public.contacts c where c.id = conversation.contact_id)
  );
  if phone is null then
    raise exception 'This conversation has no phone number.' using errcode = '22023';
  end if;

  if conversation.contact_id is not null and exists (
    select 1 from public.message_opt_outs o
    where o.contact_id = conversation.contact_id and o.channel = 'sms'
  ) then
    raise exception 'This customer opted out of texts. Do not text them.' using errcode = '42501';
  end if;

  select cm.body into last_text
  from public.conversation_messages cm
  where cm.conversation_id = conversation.id and cm.direction = 'inbound' and cm.channel = 'sms'
  order by cm.received_at desc
  limit 1;

  if last_text ~* '^\s*(stop|stopall|unsubscribe|cancel|end|quit)\s*[.!]*\s*$' then
    if conversation.contact_id is not null then
      insert into public.message_opt_outs (contact_id, channel, org_id)
      values (conversation.contact_id, 'sms', company)
      on conflict do nothing;
    else
      update public.conversations
      set agent_closed_at = now(), agent_closed_reason = 'Replied STOP'
      where id = conversation.id;
    end if;
    raise exception 'The customer replied STOP. They are now opted out; do not text them.' using errcode = '42501';
  end if;

  if not exists (
    select 1 from private.org_messaging
    where org_id = company and quo_api_key is not null and quo_from_number is not null
  ) then
    raise exception 'Texting is not set up (Quo is not connected).' using errcode = '22023';
  end if;

  if local_hour < 8 or local_hour >= 20 then
    raise exception 'Texts only go out from 8 AM to 8 PM company time (it is now % there). Try again later.',
      to_char(now() at time zone zone, 'FMHH12:MI AM') using errcode = '22023';
  end if;

  perform private.set_acting_org(company);
  insert into public.outbound_messages (
    id, org_id, contact_id, conversation_id, channel, body, to_override, created_by, sent_by_agent
  )
  values (
    message_id, company, conversation.contact_id, conversation.id, 'sms', btrim(requested_body), phone, null, true
  );
  perform private.touch_conversation(
    conversation.id, 'sms', 'outbound', private.message_preview(requested_body, null, false), now(), false
  );
  return jsonb_build_object('messageId', message_id, 'status', 'queued',
    'note', 'Sends within a minute from the company''s number.');
end
$function$;

do $patch$
declare
  body text;
  old_piece text;
  new_piece text;
begin
  body := pg_get_functiondef('public.workflow_send_text(uuid,text,text,text,text,text,boolean,boolean,text,text)'::regprocedure);
  old_piece := '    sent := case when card.lead_id is not null
      then public.agent_send_text(company, card.lead_id, requested_body)
      else public.agent_text_inquiry(company, card.conversation_id, requested_body) end;';
  new_piece := '    sent := case when card.lead_id is not null
      then public.agent_send_text(company, card.lead_id, requested_body)
      else private.workflow_send_conversation_sms(company, card.conversation_id, requested_body) end;';
  if position(old_piece in body) = 0 then
    raise exception 'workflow_send_text changed (agent_text_inquiry)';
  end if;
  execute replace(body, old_piece, new_piece);
end
$patch$;
