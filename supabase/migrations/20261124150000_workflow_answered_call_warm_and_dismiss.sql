-- 1. Answered outbound calls (15s+) on Cold leads move the card to Warm leads
--    (matching the Cold Flow's Answered -> Warm leads path) and clear any Cold
--    flow_node_id so the card enters Warm leads cleanly.
-- 2. Marking "No reply needed" also clears actionable flags (needs_attention,
--    reply_ready, ready_to_book, follow_up_due) and any pending unsent draft,
--    saving a snapshot on the trail row so Undo restores them faithfully.

do $patch$
declare
  body text;
  old_piece text;
  new_piece text;
begin
  body := pg_get_functiondef('private.workflow_message_arrived()'::regprocedure);
  old_piece := '    elsif answered then
      perform private.workflow_apply(card.id, ''land_team'', ''answered_call'',
        ''We called them from Quo and they picked up: Asmaa reads the call'',
        signal_kind, remove_labels => array[''waiting_on_them'', ''follow_up_due''],
        next_read => case when card.stage = ''maybe'' then ''sort'' else ''after_call'' end,
        discard => true, clear_follow_up => true, seen_at => new.received_at);';
  new_piece := '    elsif answered then
      perform private.workflow_apply(card.id, ''land_team'', ''answered_call'',
        case when card.stage = ''cold''
          then ''We called them from Quo and they picked up: moved to Warm leads, Asmaa reads the call''
          else ''We called them from Quo and they picked up: Asmaa reads the call'' end,
        signal_kind,
        move_to => case when card.stage = ''cold'' then ''warm'' end,
        remove_labels => array[''waiting_on_them'', ''follow_up_due''],
        next_read => case when card.stage = ''maybe'' then ''sort'' else ''after_call'' end,
        discard => true, clear_follow_up => true, seen_at => new.received_at);
      if card.stage = ''cold'' then
        update public.workflow_cards set flow_node_id = null where id = card.id;
      end if;';
  if position(old_piece in body) = 0 then
    raise exception 'workflow_message_arrived changed (answered_call)';
  end if;
  execute replace(body, old_piece, new_piece);
end
$patch$;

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
  dropping constant text[] := array['needs_attention', 'reply_ready', 'ready_to_book', 'follow_up_due'];
  kept jsonb;
  removed_keys text[];
  prev_snapshot jsonb;
begin
  select * into card from public.workflow_cards where id = requested_card and org_id = company for update;
  if not found then
    raise exception 'That card is gone.' using errcode = 'P0002';
  end if;
  if card.stage not in ('maybe', 'cold', 'warm', 'booked') then
    raise exception 'Only an active card can be dismissed.' using errcode = '22023';
  end if;
  dismiss_at := greatest(now(), coalesce(private.workflow_unanswered_since(card), now()));
  kept := coalesce(
    (select jsonb_agg(l) from jsonb_array_elements(card.labels) l where not (l ->> 'key' = any(dropping))),
    '[]'::jsonb
  );
  removed_keys := coalesce(
    (select array_agg(l ->> 'key') from jsonb_array_elements(card.labels) l where l ->> 'key' = any(dropping)),
    '{}'::text[]
  );
  prev_snapshot := jsonb_build_object(
    'previous', jsonb_build_object(
      'labels', card.labels,
      'suggestion', card.suggestion,
      'suggested_at', card.suggested_at,
      'reason', card.reason,
      'read_step', card.read_step
    )
  );
  update public.workflow_cards
  set dismissed_at = dismiss_at,
      labels = kept,
      suggestion = null,
      suggested_at = null,
      read_step = null,
      draft_claimed_at = null,
      reason = (select left(l ->> 'reason', 500) from jsonb_array_elements(kept) l
        where l ->> 'key' = 'needs_attention' or l ->> 'key' like 'closed\_%' order by l ->> 'at' desc limit 1),
      snoozed_at = case when snoozed_until is not null and snoozed_until <= now() then null else snoozed_at end,
      snoozed_until = case when snoozed_until is not null and snoozed_until <= now() then null else snoozed_until end,
      updated_at = now()
  where id = card.id;
  perform private.workflow_trace(
    company,
    card.id,
    card.conversation_id,
    null,
    'manager',
    'dismissed',
    'Marked no reply needed',
    removed => removed_keys,
    actor_kind => 'manager',
    more => prev_snapshot
  );
  return jsonb_build_object('cardId', card.id);
end
$function$;
revoke all on function public.workflow_dismiss_reply(uuid) from public, anon;
grant execute on function public.workflow_dismiss_reply(uuid) to authenticated;

create or replace function public.workflow_undismiss_reply(requested_card uuid)
 returns jsonb
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
  card public.workflow_cards%rowtype;
  prev jsonb;
begin
  select * into card from public.workflow_cards where id = requested_card and org_id = company for update;
  if not found then
    raise exception 'That card is gone.' using errcode = 'P0002';
  end if;
  select t.detail -> 'previous' into prev
  from public.workflow_trail t
  where t.card_id = card.id and t.org_id = company and t.check_key = 'dismissed'
  order by t.at desc
  limit 1;

  if prev is not null and card.suggestion is null and card.read_step is null then
    update public.workflow_cards
    set dismissed_at = null,
        labels = coalesce(prev -> 'labels', labels),
        suggestion = case when prev ? 'suggestion' and jsonb_typeof(prev -> 'suggestion') <> 'null' then prev -> 'suggestion' else suggestion end,
        suggested_at = case when nullif(prev ->> 'suggested_at', '') is not null then (prev ->> 'suggested_at')::timestamptz else suggested_at end,
        reason = case when prev ? 'reason' then prev ->> 'reason' else reason end,
        read_step = case when nullif(prev ->> 'read_step', '') is not null then prev ->> 'read_step' else read_step end,
        updated_at = now()
    where id = card.id;
  else
    update public.workflow_cards
    set dismissed_at = null,
        updated_at = now()
    where id = card.id;
  end if;

  perform private.workflow_log(card.id, company, 'undismissed', 'Undid no reply needed');
  return jsonb_build_object('cardId', card.id);
end
$function$;
revoke all on function public.workflow_undismiss_reply(uuid) from public, anon;
grant execute on function public.workflow_undismiss_reply(uuid) to authenticated;
