-- When a manager-set snooze reminder comes due and the card still has no draft
-- (or an older "Nothing to send now" from before the reminder), queue a
-- follow_up read automatically so the follow-up text is already ready to review
-- when they open the card.

create or replace function public.workflow_claim_reads(requested_limit integer default 3)
 returns table(kind text, id uuid, org_id uuid)
 language plpgsql
 security definer
 set search_path to ''
as $function$
#variable_conflict use_column
begin
  -- Queue due snooze reminders that don't have a fresh draft yet.
  update public.workflow_cards w
  set read_step = 'follow_up', draft_claimed_at = null, updated_at = now()
  where w.stage in ('maybe', 'cold', 'warm')
    and w.read_step is null
    and private.workflow_uses(w.org_id)
    and private.workflow_reminder_due(w) is not null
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

revoke all on function public.workflow_claim_reads(integer) from public, anon, authenticated;
grant execute on function public.workflow_claim_reads(integer) to service_role;
