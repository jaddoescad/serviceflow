-- Dismiss "Waiting for a reply" without snoozing the card: clears the red halo,
-- top red bar and any pending read on the current message, while keeping the card
-- normal in its column. A newer inbound message still surfaces as waiting again.

alter table public.workflow_cards
  add column if not exists dismissed_at timestamptz;

create or replace function public.workflow_dismiss_reply(requested_card uuid)
 returns jsonb
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
  card public.workflow_cards%rowtype;
  dismiss_at timestamptz;
begin
  select * into card from public.workflow_cards where id = requested_card and org_id = company for update;
  if not found then
    raise exception 'That card is gone.' using errcode = 'P0002';
  end if;
  if card.stage not in ('maybe', 'cold', 'warm', 'booked') then
    raise exception 'Only an active card can be dismissed.' using errcode = '22023';
  end if;
  dismiss_at := greatest(now(), coalesce(private.workflow_unanswered_since(card), now()));
  update public.workflow_cards
  set dismissed_at = dismiss_at,
      read_step = null,
      snoozed_at = case when snoozed_until is not null and snoozed_until <= now() then null else snoozed_at end,
      snoozed_until = case when snoozed_until is not null and snoozed_until <= now() then null else snoozed_until end,
      updated_at = now()
  where id = card.id;
  perform private.workflow_log(card.id, company, 'dismissed', 'Marked no reply needed');
  return jsonb_build_object('cardId', card.id);
end
$function$;
revoke all on function public.workflow_dismiss_reply(uuid) from public, anon;
grant execute on function public.workflow_dismiss_reply(uuid) to authenticated;

-- Wire dismissed_at into unanswered_since and expose unansweredSince on workflow_card.
do $patch$
declare
  targets text[][] := array[
    array['private.workflow_unanswered_since(public.workflow_cards)',
          'and (o.conversation_id = any(convs.ids) or (card.lead_id is not null and o.record_id = card.lead_id)))) as at',
          'and (o.conversation_id = any(convs.ids) or (card.lead_id is not null and o.record_id = card.lead_id))),
      card.dismissed_at) as at'],
    array['public.workflow_card(uuid)',
          '''snoozed'', private.workflow_snoozed(card), ''snoozedUntil'', card.snoozed_until,',
          '''unansweredSince'', private.workflow_unanswered_since(card),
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
