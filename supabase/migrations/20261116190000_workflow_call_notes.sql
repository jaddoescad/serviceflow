-- Appointment workflows: drafting waits for what was said on a call.
-- Quo writes a call's summary and transcript a few minutes after it ends, and
-- ServiceFlow only fetches them when a card is drafted or opened, so a draft
-- made right after a call could miss them ("Outgoing call has no notes").
--   * The background drafter fetches notes for calls that ended in the last
--     45 minutes (workflow_calls_awaiting_notes) before it drafts.
--   * Drafting a card waits up to 30 minutes for a picked-up call's notes.
--   * When notes arrive for a call newer than the card's suggestion, the
--     suggestion is dropped (and Needs you goes back to New) so it's
--     drafted again knowing what was said.

create or replace function public.workflow_calls_awaiting_notes(requested_limit integer default 5)
 returns table (org_id uuid, call_id text)
 language sql
 stable
 security definer
 set search_path to ''
as $function$
  select cv.org_id, cm.provider_message_id
  from public.conversation_messages cm
  join public.conversations cv on cv.id = cm.conversation_id
  where cm.channel = 'call' and cm.provider_message_id is not null
    and coalesce((cm.call ->> 'answered')::boolean, false) and coalesce((cm.call ->> 'duration')::integer, 0) >= 15
    and cm.call ->> 'notesStatus' is null
    and cm.received_at > now() - interval '45 minutes'
    and exists (select 1 from public.workflow_cards w where w.org_id = cv.org_id and w.stage not in ('booked', 'closed')
      and cm.conversation_id = any(private.workflow_conversations(w)))
  order by cm.received_at
  limit greatest(1, least(coalesce(requested_limit, 5), 20))
$function$;

revoke all on function public.workflow_calls_awaiting_notes(integer) from public, anon, authenticated;
grant execute on function public.workflow_calls_awaiting_notes(integer) to service_role;

create or replace function private.workflow_call_notes_arrived()
 returns trigger
 language plpgsql
 security definer
 set search_path to ''
as $function$
begin
  if new.channel <> 'call' or (new.call ->> 'notesStatus') is distinct from 'completed'
    or (old.call ->> 'notesStatus') is not distinct from 'completed' then
    return null;
  end if;
  update public.workflow_cards w set
    suggestion = null, suggested_at = null,
    stage = case when w.stage = 'needs_you' then 'new' else w.stage end,
    reason = case when w.stage = 'needs_you' then null else w.reason end,
    draft_claimed_at = null,
    updated_at = now()
  where w.stage in ('new', 'communication', 'needs_you')
    and w.suggested_at is not null and w.suggested_at > new.received_at
    and new.conversation_id = any(private.workflow_conversations(w));
  return null;
end
$function$;

drop trigger if exists workflow_call_notes_arrived on public.conversation_messages;
create trigger workflow_call_notes_arrived after update of call on public.conversation_messages
  for each row execute function private.workflow_call_notes_arrived();

create or replace function public.workflow_claim_drafts(requested_limit integer default 3)
 returns table (id uuid, org_id uuid)
 language plpgsql
 security definer
 set search_path to ''
as $function$
begin
  return query
  with due as (
    select w.id from public.workflow_cards w
    where w.stage in ('new', 'communication') and w.suggestion is null
      and w.activity_at < now() - interval '1 minute'
      and exists (select 1 from private.workflow_settings s where s.org_id = w.org_id and btrim(coalesce(s.prompt, '')) <> '')
      and (w.draft_claimed_at is null or w.draft_claimed_at < w.activity_at or w.draft_claimed_at < now() - interval '30 minutes')
      and not exists (
        select 1 from public.conversation_messages cm
        where cm.conversation_id = any(private.workflow_conversations(w)) and cm.channel = 'call'
          and coalesce((cm.call ->> 'answered')::boolean, false) and coalesce((cm.call ->> 'duration')::integer, 0) >= 15
          and cm.call ->> 'notesStatus' is null and cm.received_at > now() - interval '30 minutes')
    order by w.activity_at
    limit greatest(1, least(coalesce(requested_limit, 3), 10))
    for update skip locked)
  update public.workflow_cards w set draft_claimed_at = now()
  from due where w.id = due.id
  returning w.id, w.org_id;
end
$function$;

revoke all on function public.workflow_claim_drafts(integer) from public, anon, authenticated;
grant execute on function public.workflow_claim_drafts(integer) to service_role;
