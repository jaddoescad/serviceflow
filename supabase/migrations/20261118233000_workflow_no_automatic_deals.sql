-- Appointment workflows never make a deal on their own. A deal is made only
-- when someone clicks: "It's a lead" on a Maybe lead, or Book. Asmaa saying
-- "it's a lead", or a reply going out, leaves the card a Maybe lead.
-- The three deals made automatically (Charles Anido by email today; Laith and
-- Syed when Asmaa sorted them on Nov 17) are taken back: their cards return to
-- Maybe lead and their conversations to the number or email they came from.

do $patch$
declare
  body text;
  old_text text;
begin
  -- Sort: "it's a lead" no longer makes the deal.
  body := pg_get_functiondef('public.workflow_save_read(uuid,text,jsonb)'::regprocedure);
  old_text := '      card := private.workflow_lead(company, card, given ->> ''name'', given ->> ''address'', given ->> ''email'', given ->> ''request'', false,
        given ->> ''phone'');
      if card.lead_id is not null then';
  if position(old_text in body) = 0 then raise exception 'workflow_save_read changed (lead)'; end if;
  body := replace(body, old_text, '      -- Deals are only made by a person (It''s a lead, or Book); what she read is kept for then.
      update public.conversations set name = coalesce(nullif(btrim(name), ''''), left(btrim(given ->> ''name''), 160))
      where id = card.conversation_id and nullif(btrim(given ->> ''name''), '''') is not null;
      if card.lead_id is not null then');
  old_text := '''A lead, no deal yet: stays a Maybe lead while Asmaa gets their name''';
  if position(old_text in body) = 0 then raise exception 'workflow_save_read changed (no deal)'; end if;
  body := replace(body, old_text, '''A lead: stays a Maybe lead until you make the deal (It''''s a lead)''');
  execute body;

  -- Sending a reply never makes a deal either; it only fills the blanks on an existing one.
  body := pg_get_functiondef('public.workflow_send_text(uuid,text,text,text,text,text,boolean,boolean,text,text)'::regprocedure);
  old_text := '  card := private.workflow_lead(company, card, requested_name, requested_address, requested_email, requested_request, false, requested_phone);
  channel :=';
  if position(old_text in body) = 0 then raise exception 'workflow_send_text changed (lead)'; end if;
  body := replace(body, old_text, '  if card.lead_id is not null then
    card := private.workflow_lead(company, card, requested_name, requested_address, requested_email, requested_request, false, requested_phone);
  end if;
  channel :=');
  old_text := '  card := private.workflow_deal_made(card);
';
  if position(old_text in body) = 0 then raise exception 'workflow_send_text changed (deal made)'; end if;
  body := replace(body, old_text, '');
  execute body;
end
$patch$;

drop function private.workflow_deal_made(public.workflow_cards);

-- A new project from a customer we know: a Maybe lead for you to look at, no deal.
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
  line text := left(coalesce(nullif(btrim(requested_read ->> 'summary'), ''), nullif(btrim(requested_read ->> 'reason'), ''), 'Sorted'), 300);
  made uuid;
begin
  select * into conversation from public.conversations where id = requested_conversation and org_id = company;
  if not found then
    raise exception 'That conversation is gone.' using errcode = 'P0002';
  end if;
  delete from private.workflow_sorts where conversation_id = conversation.id;
  if verdict = 'new_project' and conversation.contact_id is not null then
    -- Their old card keeps its deal; this conversation starts the new one.
    update public.workflow_cards set conversation_id = null, updated_at = now() where conversation_id = conversation.id;
    made := private.workflow_new_card(company, conversation.id, null, 'text', 'maybe', '[{"key": "returning_customer"}]'::jsonb, 'lead_replies',
      'sort', 'new_project', 'A new project from a customer we know: Maybe lead until you make the deal (' || line || ')', null, now(), 'asmaa');
    update public.workflow_trail set detail = requested_read -> 'detail' where card_id = made and step = 'sort';
    return jsonb_build_object('next', 'lead_replies', 'cardId', made);
  end if;
  perform private.workflow_trace(company, null, conversation.id, null, 'sort', verdict, line || ': panel only',
    actor_kind => 'asmaa', more => requested_read -> 'detail');
  return jsonb_build_object('next', null);
end
$function$;

-- Take back the deals made automatically.
do $$
declare
  d record;
  card public.workflow_cards%rowtype;
  conv uuid;
  back_to text;
begin
  for d in
    select l.id, l.org_id, l.contact_id, c.name, nullif(btrim(c.phone), '') as phone, lower(nullif(btrim(c.email), '')) as email
    from public.leads l join public.contacts c on c.id = l.contact_id
    where l.id in ('8dfba84a-99c3-4f40-bc51-5ef8c12ac918', 'f3b08a1e-9bdf-49a8-87db-45d154706c7d', 'f2760706-d52d-463c-9d07-91cfe3204a6f')
      and not exists (select 1 from public.appointments a where a.project_id = l.id)
      and not exists (select 1 from public.quotes q where q.lead_id = l.id)
      and not exists (select 1 from public.jobs j where j.lead_id = l.id)
  loop
    perform set_config('serviceflow.org_id', d.org_id::text, true);
    back_to := coalesce(d.phone, d.email);
    select * into card from public.workflow_cards where lead_id = d.id;
    -- Their conversation goes back to the number or email it came from.
    select id into conv from public.conversations where contact_id = d.contact_id order by last_message_at desc nulls last limit 1;
    update public.conversations set contact_id = null, handle = back_to, name = coalesce(nullif(btrim(name), ''), d.name)
    where contact_id = d.contact_id;
    update public.conversation_messages set record_id = null where record_id = d.id;
    update public.outbound_messages set
      to_override = coalesce(to_override, case channel when 'email' then d.email else d.phone end),
      contact_id = null, record_id = null
    where contact_id = d.contact_id or record_id = d.id;
    if card.id is not null then
      update public.workflow_cards set lead_id = null, conversation_id = coalesce(conversation_id, conv), updated_at = now() where id = card.id;
      perform private.workflow_apply(card.id, 'manager', 'deal_removed',
        'The deal was made automatically, so it was taken back: Maybe lead. Deals are only made by you.', null,
        move_to => 'maybe', reopen => true, next_read => '');
    end if;
    delete from public.project_notes where project_id = d.id;
    delete from public.pipeline_placements where record_id = d.id;
    delete from public.leads where id = d.id;
    delete from public.contacts c where c.id = d.contact_id
      and not exists (select 1 from public.leads l where l.contact_id = c.id)
      and not exists (select 1 from public.jobs j where j.contact_id = c.id);
  end loop;
end
$$;
