-- Prevent snooze reminders from auto-drafting a new "Reply ready" text right
-- after we already sent a message and scheduled a future follow-up.

-- 1. A snooze reminder is no longer due once we've texted/called since snoozing,
--    once the customer replied, or once a future follow_up_at is already scheduled.
create or replace function private.workflow_reminder_due(card public.workflow_cards)
 returns timestamptz
 language sql
 stable security definer
 set search_path to ''
as $function$
  select case when card.snoozed_at is not null
    and card.snoozed_until <= now()
    and (card.follow_up_at is null or card.follow_up_at <= now())
    and not exists (
      select 1 from public.conversation_messages m
      where m.conversation_id = any(private.workflow_conversations(card))
        and (
          (m.direction = 'inbound' and m.received_at > card.snoozed_at and m.received_at < card.snoozed_until)
          or (m.direction = 'outbound' and m.channel in ('sms', 'email') and m.received_at > card.snoozed_at)
        )
    )
    and not exists (
      select 1 from public.workflow_trail t
      where t.card_id = card.id and t.check_key = 'sent_text' and t.at > card.snoozed_at
    )
    then card.snoozed_until end
$function$;
revoke all on function private.workflow_reminder_due(public.workflow_cards) from public, anon, authenticated;

-- 2. Clear snooze fields whenever a text/email is sent from the card, and guard
--    workflow_claim_reads from queuing follow_up drafts while waiting on a future follow_up_at.
do $patch$
declare
  body text;
  old_piece text;
  new_piece text;
begin
  body := pg_get_functiondef('public.workflow_send_text(uuid,text,text,text,text,text,boolean,boolean,text,text)'::regprocedure);
  old_piece := 'return jsonb_build_object(''cardId'', card.id, ''channel'', channel);';
  new_piece := 'update public.workflow_cards set snoozed_at = null, snoozed_until = null where id = card.id and (snoozed_at is not null or snoozed_until is not null);
  return jsonb_build_object(''cardId'', card.id, ''channel'', channel);';
  if position(old_piece in body) = 0 then
    raise exception 'workflow_send_text changed';
  end if;
  execute replace(body, old_piece, new_piece);
end
$patch$;

create or replace function public.workflow_claim_reads(requested_limit integer default 3)
 returns table(kind text, id uuid, org_id uuid)
 language plpgsql
 security definer
 set search_path to ''
as $function$
#variable_conflict use_column
begin
  -- Queue due snooze reminders only when no future follow-up is scheduled and we aren't already waiting on them.
  update public.workflow_cards w
  set read_step = 'follow_up', draft_claimed_at = null, updated_at = now()
  where w.stage in ('maybe', 'cold', 'warm')
    and w.read_step is null
    and private.workflow_uses(w.org_id)
    and private.workflow_reminder_due(w) is not null
    and (w.follow_up_at is null or w.follow_up_at <= now())
    and not exists (
      select 1 from jsonb_array_elements(w.labels) l where l ->> 'key' = 'waiting_on_them'
    )
    and (w.suggested_at is null or w.suggested_at < w.snoozed_until)
    and (w.draft_claimed_at is null or w.draft_claimed_at < w.snoozed_until)
    and coalesce(w.suggestion ->> 'action', 'none') = 'none';

  return query
  with due as (
    select w.id from public.workflow_cards w
    where w.stage in ('maybe', 'cold', 'warm') and w.read_step is not null
      and (
        w.read_step in ('flow_wait', 'flow_call_no_answer', 'flow_text_sent')
        or (w.read_step = 'follow_up' and private.workflow_reminder_due(w) is not null)
        or w.activity_at < now() - interval '1 minute'
      )
      and not (w.read_step = 'follow_up' and w.follow_up_at > now())
      and private.workflow_uses(w.org_id) and not private.workflow_snoozed(w)
      and (w.draft_claimed_at is null or w.draft_claimed_at < now() - interval '10 minutes')
      and not exists (
        select 1 from public.conversation_messages cm
        where cm.conversation_id = any(private.workflow_conversations(w)) and cm.channel = 'call'
          and coalesce((cm.call ->> 'answered')::boolean, false) and coalesce((cm.call ->> 'duration')::integer, 0) >= 15
          and cm.call ->> 'notesStatus' is null and cm.received_at > now() - interval '30 minutes')
    order by w.activity_at
    limit greatest(1, least(coalesce(requested_limit, 3), 10))
    for update skip locked),
  claimed as (
    update public.workflow_cards w set draft_claimed_at = now()
    from due where w.id = due.id
    returning w.id, w.org_id)
  select 'card'::text, c.id, c.org_id from claimed c;

  return query
  with due as (
    select s.conversation_id from private.workflow_sorts s
    where s.due_at < now() - interval '1 minute'
      and (s.claimed_at is null or s.claimed_at < now() - interval '10 minutes')
    order by s.due_at
    limit 3
    for update skip locked),
  claimed as (
    update private.workflow_sorts s set claimed_at = now()
    from due where s.conversation_id = due.conversation_id
    returning s.conversation_id, s.org_id)
  select 'sort'::text, c.conversation_id, c.org_id from claimed c;
end
$function$;

-- 3. Repair any open card (including Aaron Gregain) where a stale snooze reminder
--    auto-generated a bogus "Reply ready" follow-up draft after we already sent a text.
update public.workflow_cards w
set
  snoozed_at = null,
  snoozed_until = null,
  suggestion = null,
  suggested_at = null,
  read_step = null,
  labels = coalesce(
    (select jsonb_agg(l) from jsonb_array_elements(w.labels) l where l ->> 'key' not in ('reply_ready', 'follow_up_due')),
    '[]'::jsonb
  ),
  flow_node_id = case
    when w.follow_up_at > now() and w.stage = 'maybe' then 'maybe_wait_daily'
    when w.follow_up_at > now() and w.stage = 'cold' then coalesce(nullif(w.flow_node_id, ''), 'cold_wait_daily')
    when w.follow_up_at > now() and w.stage = 'warm' then coalesce(nullif(w.flow_node_id, ''), 'warm_wait_daily')
    else w.flow_node_id
  end,
  updated_at = now()
where w.stage in ('maybe', 'cold', 'warm')
  and w.snoozed_at is not null
  and w.snoozed_until <= now()
  and w.follow_up_at > now()
  and exists (
    select 1 from public.workflow_trail t
    where t.card_id = w.id and t.check_key = 'sent_text' and t.at > w.snoozed_at
  );
