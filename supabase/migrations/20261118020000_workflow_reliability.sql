-- Appointment workflows: what Asmaa may do on her own, her track record,
-- a health check and results.
--
--   * A permissions table: each kind of text is "needs approval" (the
--     default, as before) or "sends on her own". Only the first text to a
--     form lead and follow-ups can be switched; replies and bookings always
--     need a click.
--   * Every sent text records which step wrote it, whether its time was
--     changed, and whether it went out on its own, so the track record can
--     say how often her texts go out as written.
--   * A read that fails is recorded on the card's trail.
--   * workflow_scoreboard: health (overdue reads, calls waiting on notes,
--     failed reads), the track record per step, and this week's results
--     next to last week's.

alter table private.workflow_settings add column if not exists auto_steps text[] not null default '{}';

create or replace function public.get_workflow_settings()
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
  settings private.workflow_settings%rowtype;
begin
  select * into settings from private.workflow_settings where org_id = company;
  return jsonb_build_object('minutes', coalesce(settings.appointment_minutes, 60), 'followUpMax', coalesce(settings.follow_up_max, 3),
    'holdMinutes', coalesce(settings.hold_minutes, 60), 'area', settings.service_area, 'people', public.workflow_people(),
    'auto', to_jsonb(coalesce(settings.auto_steps, '{}')));
end
$function$;

-- Let Asmaa send one kind of text on her own, or go back to approval.
create or replace function public.save_workflow_auto(requested_step text, requested_on boolean)
 returns void
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
begin
  if not private.is_org_manager(company) then
    raise exception 'Only managers can change what Asmaa does on her own.' using errcode = '42501';
  end if;
  if requested_step not in ('first_text', 'follow_up') then
    raise exception 'That always needs your approval.' using errcode = '22023';
  end if;
  update private.workflow_settings set
    auto_steps = case when coalesce(requested_on, false)
      then array(select distinct s from unnest(auto_steps || array[requested_step]) s)
      else array_remove(auto_steps, requested_step) end,
    updated_by = auth.uid(), updated_at = now()
  where org_id = company;
  if not found then
    raise exception 'Set up Appointment workflows first.' using errcode = '22023';
  end if;
end
$function$;

-- Sending the text on a card. `requested_edited`: its time was changed
-- before sending. `requested_auto`: the background reader sending a text
-- that's set to go out on its own (never a signed-in person).
drop function if exists public.workflow_send_text(uuid, text, text, text, text, text);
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
    add_labels => '[{"key": "waiting_on_them"}]'::jsonb, remove_labels => array['follow_up_due'],
    next_read => '', discard => true, actor_kind => case when on_her_own then 'asmaa' else 'manager' end,
    more => jsonb_strip_nulls(jsonb_build_object('messageId', sent ->> 'messageId', 'text', left(requested_body, 1000),
      'step', recommended ->> 'step', 'edited', requested_edited, 'auto', on_her_own)),
    follow_up => private.workflow_follow_up_time(company, recommended));
  return jsonb_build_object('cardId', card.id);
end
$function$;

-- A read the background reader couldn't finish, on the card's trail.
create or replace function public.workflow_read_failed(requested_card uuid, requested_error text)
 returns void
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  card public.workflow_cards%rowtype;
begin
  select * into card from public.workflow_cards where id = requested_card;
  if not found then
    return;
  end if;
  perform private.workflow_trace(card.org_id, card.id, card.conversation_id, null, coalesce(card.read_step, 'sort'), 'failed',
    'Asmaa couldn''t read it: ' || left(coalesce(nullif(btrim(requested_error), ''), 'unknown error'), 300));
end
$function$;
revoke all on function public.workflow_read_failed(uuid, text) from public, anon, authenticated;
grant execute on function public.workflow_read_failed(uuid, text) to service_role;

-- Health, track record (30 days) and results (this week, last week).
create or replace function public.workflow_scoreboard()
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
  result jsonb;
begin
  with t as (
    select * from public.workflow_trail where org_id = company and at > now() - interval '30 days' and step <> 'history'
  ),
  sent as (
    select t.card_id, t.at, t.detail ->> 'step' as for_step, coalesce((t.detail ->> 'auto')::boolean, false) as auto,
      (t.detail ->> 'edited')::boolean as edited
    from t where t.check_key = 'sent_text'
  ),
  record as (
    select jsonb_object_agg(s.step, jsonb_build_object(
      'written', (select count(*) from t where t.step = s.step and t.check_key = 'text' and t.actor = 'asmaa'),
      'sent', (select count(*) from sent where sent.for_step = s.step),
      'asWritten', (select count(*) from sent where sent.for_step = s.step and sent.edited is not true),
      'timeChanged', (select count(*) from sent where sent.for_step = s.step and sent.edited),
      'auto', (select count(*) from sent where sent.for_step = s.step and sent.auto))) as j
    from unnest(array['first_text', 'maybe_reply', 'lead_replies', 'follow_up', 'after_call']) as s(step)
  ),
  spans as (
    select 'thisWeek' as k, now() - interval '7 days' as a, now() as b
    union all select 'lastWeek', now() - interval '14 days', now() - interval '7 days'
  ),
  results as (
    select jsonb_object_agg(p.k, jsonb_build_object(
      'newLeads', (select count(*) from t where t.at >= p.a and t.at < p.b
        and ((t.step = 'land_form' and t.check_key = 'new_card')
          or (t.step = 'land_message' and t.check_key in ('unknown_number', 'known_contact')))),
      'sorted', (select count(*) from t where t.at >= p.a and t.at < p.b and t.step = 'sort' and t.actor = 'asmaa'),
      'reversed', (select count(*) from t m where m.at >= p.a and m.at < p.b and m.actor = 'manager'
        and exists (select 1 from t r where r.card_id = m.card_id and r.step = 'rule_sort' and r.at < m.at
          and ((m.check_key = 'reopened' and r.check_key in ('not_a_lead', 'spam'))
            or (m.check_key = 'closed' and r.check_key = 'confirmed'
              and m.labels_added && array['closed_not_a_lead', 'closed_spam'])))),
      'textsSent', (select count(*) from sent where sent.at >= p.a and sent.at < p.b),
      'booked', (select count(*) from t where t.at >= p.a and t.at < p.b and t.to_stage = 'booked'),
      'firstTextMinutes', (
        select round((percentile_cont(0.5) within group (order by extract(epoch from (f.first_sent - f.came_in)) / 60))::numeric)
        from (
          select n.at as came_in, (select min(sent.at) from sent where sent.card_id = n.card_id and sent.at >= n.at) as first_sent
          from t n where n.at >= p.a and n.at < p.b and n.step = 'land_form' and n.check_key = 'new_card') f
        where f.first_sent is not null))) as j
    from spans p
  ),
  open_cards as (
    select c.* from public.workflow_cards c where c.org_id = company and c.stage in ('maybe', 'cold', 'warm')
  ),
  yours as (
    select c.activity_at from open_cards c
    where exists (select 1 from jsonb_array_elements(c.labels) l where l ->> 'key' in ('reply_ready', 'ready_to_book', 'needs_attention'))
  )
  select jsonb_build_object(
    'health', jsonb_build_object(
      'overdue', (select count(*) from open_cards c where c.read_step is not null and c.activity_at < now() - interval '10 minutes'
        and (c.draft_claimed_at is null or c.draft_claimed_at < now() - interval '10 minutes')),
      'callsWaiting', (select count(*) from public.conversation_messages cm
        where cm.channel = 'call' and coalesce((cm.call ->> 'answered')::boolean, false)
          and coalesce((cm.call ->> 'duration')::integer, 0) >= 15 and cm.call ->> 'notesStatus' is null
          and cm.received_at > now() - interval '24 hours' and cm.received_at < now() - interval '15 minutes'
          and exists (select 1 from open_cards c where cm.conversation_id = any(private.workflow_conversations(c)))),
      'failed', (select count(*) from t where t.check_key = 'failed' and t.at > now() - interval '24 hours'),
      'lastReadAt', (select max(t.at) from t where t.actor = 'asmaa')),
    'waiting', jsonb_build_object('yours', (select count(*) from yours), 'oldest', (select min(activity_at) from yours)),
    'record', (select j from record),
    'results', (select j from results))
  into result;
  return result;
end
$function$;
