-- 1. Snooze always pauses scheduled Flow follow-ups until the snooze ends or the customer replies.
-- 2. Allow staff to modify or turn off the follow-up time directly under the last sent message.

create or replace function private.workflow_follow_ups_due()
 returns integer
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  card public.workflow_cards;
  moved integer := 0;
begin
  for card in
    select * from public.workflow_cards w
    where w.stage in ('maybe', 'cold', 'warm')
      and w.follow_up_at <= now()
      and not private.workflow_snoozed(w)
    for update skip locked
  loop
    if nullif(btrim(card.flow_node_id), '') is not null then
      perform private.workflow_apply(
        card.id,
        'flow_wait',
        card.flow_node_id,
        'Flow wait finished: advancing to next step',
        'follow_up_time',
        remove_labels => array['waiting_on_them'],
        next_read => 'flow_wait',
        clear_follow_up => true
      );
    else
      -- Legacy card with no Flow wait node: clear the stale timer without hidden action.
      update public.workflow_cards
      set follow_up_at = null, updated_at = now()
      where id = card.id;
    end if;
    moved := moved + 1;
  end loop;
  return moved;
end
$function$;

create or replace function public.workflow_set_follow_up(
  requested_card uuid,
  requested_at timestamptz default null
)
 returns jsonb
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
  zone text := coalesce((select timezone from public.organizations where id = company), 'America/Toronto');
  card public.workflow_cards%rowtype;
  fallback_node text;
begin
  select * into card from public.workflow_cards where id = requested_card and org_id = company for update;
  if not found then
    raise exception 'That card is gone.' using errcode = 'P0002';
  end if;
  if card.stage not in ('maybe', 'cold', 'warm') then
    raise exception 'Only an open card can schedule a follow-up.' using errcode = '22023';
  end if;
  if requested_at is not null and (requested_at <= now() or requested_at > now() + interval '180 days') then
    raise exception 'Pick a follow-up time in the future (within 6 months).' using errcode = '22023';
  end if;

  if requested_at is null then
    perform private.workflow_apply(
      card.id,
      'manager',
      'follow_up_cleared',
      'Turned off follow-up for this message',
      'manager',
      remove_labels => array['follow_up_due'],
      clear_follow_up => true,
      actor_kind => 'manager'
    );
    return jsonb_build_object('cardId', card.id, 'followUpAt', null);
  end if;

  fallback_node := case card.stage
    when 'cold' then 'cold_wait_daily'
    when 'warm' then 'warm_wait_daily'
    else 'maybe_wait_daily'
  end;

  perform private.workflow_apply(
    card.id,
    'manager',
    'follow_up_set',
    'Follow-up set for ' || to_char(requested_at at time zone zone, 'FMDay, FMMonth FMDD "at" FMHH12:MI AM'),
    'manager',
    add_labels => '[{"key": "waiting_on_them"}]'::jsonb,
    remove_labels => array['follow_up_due'],
    follow_up => requested_at,
    actor_kind => 'manager'
  );

  update public.workflow_cards
  set flow_node_id = coalesce(nullif(btrim(flow_node_id), ''), fallback_node),
      updated_at = now()
  where id = card.id;

  return jsonb_build_object('cardId', card.id, 'followUpAt', requested_at);
end
$function$;

revoke all on function public.workflow_set_follow_up(uuid, timestamptz) from public, anon;
grant execute on function public.workflow_set_follow_up(uuid, timestamptz) to authenticated, service_role;
