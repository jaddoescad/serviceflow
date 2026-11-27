-- Snooze a card: off the list until they message us, or until a reminder
-- date (then it comes back on top as a reminder, sooner if they message).
-- While snoozed a card isn't "waiting for a reply" (no red halo, not in the
-- red bar) and Asmaa doesn't read it. Snoozing and waking go on its trail.

alter table public.workflow_cards
  add column if not exists snoozed_at timestamptz,
  add column if not exists snoozed_until timestamptz;

-- Snoozed now: set, the reminder (if any) still ahead, and nothing from them since.
create or replace function private.workflow_snoozed(card public.workflow_cards)
 returns boolean
 language sql
 stable security definer
 set search_path to ''
as $function$
  select card.snoozed_at is not null
    and (card.snoozed_until is null or card.snoozed_until > now())
    and not exists (
      select 1 from public.conversation_messages m
      where m.conversation_id = any(private.workflow_conversations(card)) and m.direction = 'inbound'
        and m.received_at > card.snoozed_at)
$function$;
revoke all on function private.workflow_snoozed(public.workflow_cards) from public, anon, authenticated;

-- A reminder that came due (and they didn't message first): waiting on us from then.
create or replace function private.workflow_reminder_due(card public.workflow_cards)
 returns timestamptz
 language sql
 stable security definer
 set search_path to ''
as $function$
  select case when card.snoozed_at is not null and card.snoozed_until <= now()
    and not exists (
      select 1 from public.conversation_messages m
      where m.conversation_id = any(private.workflow_conversations(card)) and m.direction = 'inbound'
        and m.received_at > card.snoozed_at and m.received_at < card.snoozed_until)
    then card.snoozed_until end
$function$;
revoke all on function private.workflow_reminder_due(public.workflow_cards) from public, anon, authenticated;

create or replace function public.workflow_snooze(requested_card uuid, requested_until timestamptz default null)
 returns jsonb
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
  zone text := coalesce((select timezone from public.organizations where id = company), 'America/Toronto');
  card public.workflow_cards%rowtype;
begin
  select * into card from public.workflow_cards where id = requested_card and org_id = company for update;
  if not found then
    raise exception 'That card is gone.' using errcode = 'P0002';
  end if;
  if card.stage not in ('maybe', 'cold', 'warm', 'booked') then
    raise exception 'Only an open card can be snoozed.' using errcode = '22023';
  end if;
  if requested_until is not null and (requested_until <= now() or requested_until > now() + interval '120 days') then
    raise exception 'Pick a reminder in the next few months.' using errcode = '22023';
  end if;
  update public.workflow_cards set snoozed_at = now(), snoozed_until = requested_until, updated_at = now() where id = card.id;
  perform private.workflow_log(card.id, company, 'snoozed',
    case when requested_until is null then 'Snoozed until they message'
      else 'Snoozed: remind ' || to_char(requested_until at time zone zone, 'FMDay, FMMonth FMDD "at" FMHH12:MI AM') end);
  return jsonb_build_object('cardId', card.id);
end
$function$;
revoke all on function public.workflow_snooze(uuid, timestamptz) from public, anon;
grant execute on function public.workflow_snooze(uuid, timestamptz) to authenticated;

create or replace function public.workflow_wake(requested_card uuid)
 returns jsonb
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
  card public.workflow_cards%rowtype;
begin
  select * into card from public.workflow_cards where id = requested_card and org_id = company for update;
  if not found then
    raise exception 'That card is gone.' using errcode = 'P0002';
  end if;
  if card.snoozed_at is null then
    return jsonb_build_object('cardId', card.id);
  end if;
  update public.workflow_cards set snoozed_at = null, snoozed_until = null, updated_at = now() where id = card.id;
  perform private.workflow_log(card.id, company, 'woke', 'Woke it from snooze');
  return jsonb_build_object('cardId', card.id);
end
$function$;
revoke all on function public.workflow_wake(uuid) from public, anon;
grant execute on function public.workflow_wake(uuid) to authenticated;

-- Wire it in: waiting for a reply, Asmaa's reads, the board and the card.
do $patch$
declare
  targets text[][] := array[
    array['private.workflow_unanswered_since(public.workflow_cards)',
          'card.created_at) end) as at',
          'card.created_at) end, private.workflow_reminder_due(card)) as at'],
    array['private.workflow_unanswered_since(public.workflow_cards)',
          'select case when card.stage in (',
          'select case when not private.workflow_snoozed(card) and card.stage in ('],
    array['public.workflow_claim_reads(integer)',
          'and private.workflow_uses(w.org_id)',
          'and private.workflow_uses(w.org_id) and not private.workflow_snoozed(w)'],
    array['public.workflow_board()',
          '''unansweredSince'', private.workflow_unanswered_since(w),',
          '''unansweredSince'', private.workflow_unanswered_since(w),
        ''snoozed'', private.workflow_snoozed(w), ''snoozedUntil'', w.snoozed_until,'],
    array['public.workflow_card(uuid)',
          '''createdAt'', card.created_at,',
          '''createdAt'', card.created_at,
      ''snoozed'', private.workflow_snoozed(card), ''snoozedUntil'', card.snoozed_until,']];
  i integer;
  body text;
begin
  for i in 1 .. array_length(targets, 1) loop
    body := pg_get_functiondef(targets[i][1]::regprocedure);
    if (char_length(body) - char_length(replace(body, targets[i][2], ''))) / char_length(targets[i][2]) <> 1 then
      raise exception '% changed (piece %)', targets[i][1], i;
    end if;
    execute replace(body, targets[i][2], targets[i][3]);
  end loop;
end
$patch$;
