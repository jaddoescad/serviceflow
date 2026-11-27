-- Phase 2: Unified Event Queue, Atomic Commit RPC, and 1-Minute Single Runner.
-- Eliminates staggered 10-minute follow-up & 5-minute calendar booking cron delays,
-- introduces public.workflow_events + public.workflow_commit_transition, and ensures
-- due timers & snooze wakeups run reliably every 1 minute on the server.

create table if not exists private.workflow_event_queue (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null,
  card_id uuid references public.workflow_cards(id) on delete cascade,
  conversation_id uuid,
  lead_id uuid,
  event_type text not null check (event_type in (
    'lead_created', 'inbound_message', 'outbound_message',
    'call_completed', 'call_notes_ready',
    'wait_elapsed', 'snooze_elapsed',
    'appointment_booked', 'calendar_booked', 'deal_changed',
    'manual_send'
  )),
  payload jsonb not null default '{}'::jsonb,
  status text not null default 'pending' check (status in ('pending', 'processing', 'done', 'failed')),
  available_at timestamptz not null default now(),
  attempts integer not null default 0,
  error text,
  created_at timestamptz not null default now(),
  processed_at timestamptz
);

create index if not exists workflow_event_queue_pending_idx
  on private.workflow_event_queue (available_at, created_at)
  where status = 'pending';

create index if not exists workflow_event_queue_card_idx
  on private.workflow_event_queue (card_id, created_at desc);

-- Claim pending workflow events atomically (deduplicated to oldest event per card).
create or replace function public.workflow_claim_events(requested_limit integer default 10)
 returns table(
   id uuid,
   org_id uuid,
   card_id uuid,
   conversation_id uuid,
   lead_id uuid,
   event_type text,
   payload jsonb
 )
 language plpgsql
 security definer
 set search_path to ''
as $function$
begin
  return query
  with picked as (
    select distinct on (coalesce(e.card_id, e.conversation_id, e.id)) e.id
    from private.workflow_event_queue e
    where e.status = 'pending'
      and e.available_at <= now()
      and e.attempts < 5
    order by coalesce(e.card_id, e.conversation_id, e.id), e.created_at asc
    limit greatest(1, least(coalesce(requested_limit, 10), 25))
  ),
  claimed as (
    update private.workflow_event_queue e
    set status = 'processing', attempts = e.attempts + 1
    from picked
    where e.id = picked.id and e.status = 'pending'
    returning e.id, e.org_id, e.card_id, e.conversation_id, e.lead_id, e.event_type, e.payload
  )
  select c.id, c.org_id, c.card_id, c.conversation_id, c.lead_id, c.event_type, c.payload
  from claimed c;
end
$function$;

revoke all on function public.workflow_claim_events(integer) from public, anon, authenticated;
grant execute on function public.workflow_claim_events(integer) to service_role;

-- Atomic commit RPC: applies one reducer transition to a card and marks the triggering event done.
create or replace function public.workflow_commit_transition(
  requested_card uuid,
  requested_transition jsonb,
  requested_event uuid default null
)
 returns jsonb
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
  card public.workflow_cards%rowtype;
  move_to text := nullif(btrim(requested_transition ->> 'moveTo'), '');
  reopen boolean := coalesce((requested_transition ->> 'reopen')::boolean, false);
  has_node boolean := requested_transition ? 'flowNodeId';
  next_node text := nullif(btrim(requested_transition ->> 'flowNodeId'), '');
  has_follow_up boolean := requested_transition ? 'followUpAt';
  next_follow_up timestamptz := case
    when nullif(btrim(requested_transition ->> 'followUpAt'), '') is not null
    then (requested_transition ->> 'followUpAt')::timestamptz
    else null
  end;
  clear_fu boolean := coalesce((requested_transition ->> 'clearFollowUp')::boolean, false);
  clear_snz boolean := coalesce((requested_transition ->> 'clearSnooze')::boolean, false);
  has_read boolean := requested_transition ? 'nextRead';
  next_read text := case when has_read then coalesce(requested_transition ->> 'nextRead', '') else null end;
  add_lbls jsonb := coalesce(requested_transition -> 'labelsAdd', '[]'::jsonb);
  rem_lbls text[] := coalesce(
    (select array_agg(x) from jsonb_array_elements_text(coalesce(requested_transition -> 'labelsRemove', '[]'::jsonb)) x),
    '{}'::text[]
  );
  summary_text text := coalesce(nullif(btrim(requested_transition ->> 'summary'), ''), 'Workflow transition applied');
  detail_json jsonb := requested_transition -> 'detail';
begin
  select * into card from public.workflow_cards where id = requested_card and org_id = company for update;
  if not found then
    if requested_event is not null then
      update private.workflow_event_queue set status = 'done', processed_at = now() where id = requested_event;
    end if;
    return jsonb_build_object('ok', false, 'reason', 'card_not_found');
  end if;

  card := private.workflow_apply(
    card.id,
    'reducer',
    coalesce(next_node, move_to, 'transition'),
    summary_text,
    'reducer',
    move_to => move_to,
    add_labels => add_lbls,
    remove_labels => rem_lbls,
    next_read => next_read,
    discard => (move_to is not null),
    reopen => reopen,
    actor_kind => 'rule',
    more => detail_json,
    follow_up => case when has_follow_up then next_follow_up else null end,
    clear_follow_up => clear_fu
  );

  update public.workflow_cards
  set
    flow_node_id = case
      when move_to in ('booked', 'proposal_sent', 'job_won', 'closed') then null
      when has_node then next_node
      else flow_node_id
    end,
    snoozed_at = case when clear_snz then null else snoozed_at end,
    snoozed_until = case when clear_snz then null else snoozed_until end,
    updated_at = now()
  where id = card.id;

  if requested_event is not null then
    update private.workflow_event_queue
    set status = 'done', processed_at = now(), error = null
    where id = requested_event;
  end if;

  return jsonb_build_object('ok', true, 'cardId', card.id, 'stage', card.stage);
end
$function$;

revoke all on function public.workflow_commit_transition(uuid, jsonb, uuid) from public, anon;
grant execute on function public.workflow_commit_transition(uuid, jsonb, uuid) to authenticated, service_role;

-- Unified 1-minute timer & calendar sweep called at the start of /api/workflows/draft.
-- Replaces the old staggered 10-minute workflow-follow-ups and 5-minute workflow-calendar-bookings crons.
create or replace function public.workflow_enqueue_due_timers()
 returns jsonb
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  card public.workflow_cards%rowtype;
  waits_queued integer := 0;
  snoozes_queued integer := 0;
  booked_count integer := 0;
  fallback_node text;
begin
  -- 1. Calendar bookings (now runs every 1 minute instead of every 5 minutes).
  booked_count := coalesce(private.workflow_booked_on_calendar(), 0);

  -- 2. Due Flow wait timers (follow_up_at <= now() on open, unsnoozed cards).
  for card in
    select * from public.workflow_cards w
    where w.stage in ('maybe', 'cold', 'warm')
      and w.follow_up_at is not null
      and w.follow_up_at <= now()
      and not private.workflow_snoozed(w)
    for update skip locked
  loop
    fallback_node := coalesce(
      nullif(btrim(card.flow_node_id), ''),
      case card.stage
        when 'maybe' then 'maybe_wait_daily'
        when 'cold' then 'cold_wait_daily'
        when 'warm' then 'warm_wait_daily'
        else null
      end
    );

    if fallback_node is not null then
      update public.workflow_cards
      set flow_node_id = fallback_node
      where id = card.id and flow_node_id is null;

      insert into private.workflow_event_queue (org_id, card_id, event_type, payload, status, processed_at)
      values (card.org_id, card.id, 'wait_elapsed', jsonb_build_object('flowNodeId', fallback_node), 'done', now());

      perform private.workflow_apply(
        card.id,
        'flow_wait',
        fallback_node,
        'Flow wait finished: advancing to next step',
        'follow_up_time',
        remove_labels => array['waiting_on_them'],
        next_read => 'flow_wait',
        clear_follow_up => true
      );
      waits_queued := waits_queued + 1;
    end if;
  end loop;

  -- 3. Expired snooze reminders (snoozed_until <= now(), not waiting on them, no future follow_up_at).
  for card in
    select * from public.workflow_cards w
    where w.stage in ('maybe', 'cold', 'warm')
      and w.snoozed_until is not null
      and w.snoozed_until <= now()
      and not private.workflow_snoozed(w)
      and not exists (
        select 1 from jsonb_array_elements(w.labels) l where l ->> 'key' = 'waiting_on_them'
      )
      and (w.follow_up_at is null or w.follow_up_at <= now())
      and (w.read_step is null or w.read_step = '')
      and (w.suggested_at is null or w.suggested_at < w.snoozed_until)
    for update skip locked
  loop
    insert into private.workflow_event_queue (org_id, card_id, event_type, payload, status, processed_at)
    values (card.org_id, card.id, 'snooze_elapsed', jsonb_build_object('snoozedUntil', card.snoozed_until), 'done', now());

    update public.workflow_cards
    set snoozed_at = null, snoozed_until = null, updated_at = now()
    where id = card.id;

    perform private.workflow_apply(
      card.id,
      'snooze_elapsed',
      'reminder_due',
      'Snooze reminder came due: drafting follow-up',
      'follow_up_time',
      add_labels => '[{"key": "follow_up_due"}]'::jsonb,
      remove_labels => array['waiting_on_them'],
      next_read => 'follow_up',
      clear_follow_up => true
    );
    snoozes_queued := snoozes_queued + 1;
  end loop;

  return jsonb_build_object(
    'booked', booked_count,
    'waits', waits_queued,
    'snoozes', snoozes_queued
  );
end
$function$;

revoke all on function public.workflow_enqueue_due_timers() from public, anon, authenticated;
grant execute on function public.workflow_enqueue_due_timers() to service_role;

-- Consolidate pg_cron: unschedule redundant 10-min follow-up and 5-min calendar-booking jobs
-- since workflow-drafts (every 1 min) now sweeps both via workflow_enqueue_due_timers().
do $unschedule$
declare
  j record;
begin
  if to_regclass('cron.job') is not null then
    for j in
      execute 'select jobid from cron.job where jobname in (''workflow-follow-ups'', ''workflow-calendar-bookings'')'
    loop
      execute 'select cron.unschedule($1)' using j.jobid;
    end loop;
  end if;
end
$unschedule$;

-- Repair legacy scheduled cards with flow_node_id = null so every active follow-up displays its Flow step.
update public.workflow_cards
set
  flow_node_id = case stage
    when 'maybe' then 'maybe_wait_daily'
    when 'cold' then 'cold_wait_daily'
    when 'warm' then 'warm_wait_daily'
    else flow_node_id
  end,
  updated_at = now()
where stage in ('maybe', 'cold', 'warm')
  and follow_up_at is not null
  and flow_node_id is null;
