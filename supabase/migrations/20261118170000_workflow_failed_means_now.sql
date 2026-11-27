-- Appointment workflows: "failed" means stuck now.
--
-- The health count of failed reads counted every failure in the last 24
-- hours, so a card that failed and then read fine kept the board saying
-- Asmaa was behind. It now counts open cards whose latest read failed and
-- that are still waiting to be read: it clears once the card reads.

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
      'failed', (select count(*) from open_cards c where c.read_step is not null
        and (select l.check_key from public.workflow_trail l where l.card_id = c.id order by l.at desc limit 1) = 'failed'),
      'lastReadAt', (select max(t.at) from t where t.actor = 'asmaa')),
    'waiting', jsonb_build_object('yours', (select count(*) from yours), 'oldest', (select min(activity_at) from yours)),
    'record', (select j from record),
    'results', (select j from results))
  into result;
  return result;
end
$function$;
