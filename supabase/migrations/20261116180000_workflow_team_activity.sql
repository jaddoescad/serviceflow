-- Appointment workflows: the team's own texts and calls from Quo count.
-- When someone on the team texts or calls a customer straight from Quo (not
-- through ServiceFlow; those aren't imported back), the customer's open card
-- drops its suggestion, which no longer fits:
--   * a text, or a call they didn't pick up: we spoke last, so the card waits
--     for them (follow-up the next weekday morning, unless one is set later);
--   * a call they picked up: back to New, and the background drafter reads
--     the call once Quo has its notes (up to 10 minutes after the call).
-- A card booked or closed stays as it is.

create or replace function private.workflow_message_arrived()
 returns trigger
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  conversation public.conversations%rowtype;
  what text;
  existing uuid;
  answered boolean;
begin
  if new.channel not in ('sms', 'call', 'email') then
    return null;
  end if;

  -- Ours, from Quo.
  if new.direction = 'outbound' then
    if new.channel = 'email' then
      return null;
    end if;
    -- A call counts once, when it ends; later updates (its notes) don't.
    if tg_op = 'UPDATE' and (new.channel <> 'call'
        or ((new.call ->> 'status') is not distinct from (old.call ->> 'status')
          and (new.call ->> 'answered') is not distinct from (old.call ->> 'answered'))) then
      return null;
    end if;
    if new.channel = 'call' and coalesce(new.call ->> 'status', '') not in ('completed', 'no-answer', 'busy', 'failed', 'canceled', 'missed') then
      return null;
    end if;
    -- Something old coming in with a re-import isn't news.
    if new.received_at < now() - interval '2 hours' then
      return null;
    end if;
    select * into conversation from public.conversations where id = new.conversation_id;
    if private.workflow_is_team_number(conversation.org_id, coalesce(conversation.handle,
        (select c.phone from public.contacts c where c.id = conversation.contact_id))) then
      return null;
    end if;
    select w.id into existing
    from public.workflow_cards w
    where w.org_id = conversation.org_id and w.stage not in ('booked', 'closed')
      -- Not when they've written since.
      and w.activity_at <= new.received_at
      and (w.conversation_id = conversation.id
        or (conversation.contact_id is not null
          and w.lead_id in (select l.id from public.leads l where l.contact_id = conversation.contact_id)))
    order by w.activity_at desc
    limit 1;
    if existing is null then
      return null;
    end if;
    answered := new.channel = 'call' and coalesce((new.call ->> 'answered')::boolean, false)
      and coalesce((new.call ->> 'duration')::integer, 0) >= 15;
    update public.workflow_cards w set
      stage = case when answered then 'new' else 'waiting' end,
      reason = null,
      suggestion = null,
      suggested_at = null,
      activity_at = greatest(w.activity_at, new.received_at),
      follow_up_at = case when answered then null
        else greatest(coalesce(w.follow_up_at, '-infinity'), private.workflow_next_morning(w.org_id)) end,
      updated_at = now()
    where w.id = existing;
    perform private.workflow_log(existing, conversation.org_id, 'taken',
      case when new.channel = 'sms' then 'Texted them from Quo'
        when answered then 'Called them from Quo'
        else 'Called them from Quo, no answer' end);
    return null;
  end if;

  if new.direction <> 'inbound' then
    return null;
  end if;
  if tg_op = 'UPDATE' and (new.call -> 'voicemail') is not distinct from (old.call -> 'voicemail') then
    return null;
  end if;
  select * into conversation from public.conversations where id = new.conversation_id;
  if private.workflow_is_team_number(conversation.org_id, coalesce(conversation.handle,
      (select c.phone from public.contacts c where c.id = conversation.contact_id))) then
    return null;
  end if;
  what := case
    when new.channel = 'sms' then 'text'
    when new.channel = 'email' then 'email'
    when jsonb_typeof(new.call -> 'voicemail') = 'object' then 'voicemail'
    when not coalesce((new.call ->> 'answered')::boolean, false) then 'missed_call'
    else 'call' end;

  select w.id into existing
  from public.workflow_cards w
  where w.org_id = conversation.org_id
    and (w.conversation_id = conversation.id
      or (conversation.contact_id is not null
        and w.lead_id in (select l.id from public.leads l where l.contact_id = conversation.contact_id)))
  order by (w.stage in ('communication', 'new', 'waiting', 'needs_you')) desc, w.activity_at desc
  limit 1;

  if existing is null then
    insert into public.workflow_cards (org_id, conversation_id, kind, stage, activity_at)
    values (conversation.org_id, conversation.id, what, 'communication', new.received_at);
  else
    update public.workflow_cards w set
      kind = case when what = 'voicemail' and w.kind in ('missed_call', 'call') then 'voicemail' else w.kind end,
      stage = case w.stage when 'waiting' then 'new' when 'booked' then 'communication' when 'closed' then 'communication' else w.stage end,
      reason = case when w.stage in ('booked', 'closed') then null else w.reason end,
      suggestion = case when w.stage = 'needs_you' then w.suggestion else null end,
      suggested_at = case when w.stage = 'needs_you' then w.suggested_at else null end,
      activity_at = greatest(w.activity_at, new.received_at),
      follow_up_at = null,
      updated_at = now()
    where w.id = existing;
  end if;
  return null;
end
$function$;

-- Drafting waits for Quo's notes on a call they picked up (fetched when the
-- card is drafted), up to 10 minutes after the call.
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
          and cm.call ->> 'notesStatus' is null and cm.received_at > now() - interval '10 minutes')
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
