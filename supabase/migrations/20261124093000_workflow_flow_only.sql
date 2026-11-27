-- Flow is the single source of truth for workflow execution.
-- Remove all hidden under-the-hood follow-up timers, next-morning fallbacks,
-- and hardcoded follow_up_max auto-closes from SQL so every wait, follow-up,
-- call, stage move, and close is driven strictly by the Flow graph.

alter table public.workflow_cards
  add column if not exists flow_node_id text;

alter table public.workflow_cards
  drop constraint if exists workflow_cards_read_step_check;

alter table public.workflow_cards
  add constraint workflow_cards_read_step_check
  check (read_step is null or read_step in (
    'sort', 'first_text', 'maybe_reply', 'lead_replies', 'follow_up', 'after_call',
    'flow_wait', 'flow_call_no_answer', 'flow_text_sent'
  ));

-- Apply a deterministic transition computed by the Flow engine.
create or replace function public.workflow_apply_flow_step(
  requested_card uuid,
  requested_node_id text default null,
  requested_next_read text default null,
  requested_follow_up_at timestamptz default null,
  requested_clear_follow_up boolean default false,
  requested_move_to text default null,
  requested_close_reason text default null,
  requested_attention text default null,
  requested_summary text default null
)
 returns jsonb
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
  card public.workflow_cards%rowtype;
  close_key text;
  add_lbls jsonb := '[]'::jsonb;
  rem_lbls text[] := '{}';
  target_stage text := nullif(btrim(requested_move_to), '');
  line text;
begin
  select * into card from public.workflow_cards where id = requested_card and org_id = company for update;
  if not found then
    raise exception 'That card is gone.' using errcode = 'P0002';
  end if;
  if card.stage not in ('maybe', 'cold', 'warm') then
    return jsonb_build_object('cardId', card.id, 'stage', card.stage);
  end if;

  if nullif(btrim(requested_close_reason), '') is not null then
    target_stage := 'closed';
    close_key := case requested_close_reason
      when 'no_reply' then 'closed_no_reply'
      when 'not_interested' then 'closed_not_interested'
      when 'outside_area' then 'closed_outside_area'
      when 'not_a_lead' then 'closed_not_a_lead'
      when 'spam' then 'closed_spam'
      else 'closed_dealt_with'
    end;
    add_lbls := jsonb_build_array(jsonb_build_object('key', close_key));
  elsif nullif(btrim(requested_attention), '') is not null then
    add_lbls := jsonb_build_array(jsonb_build_object('key', 'needs_attention', 'reason', left(btrim(requested_attention), 200)));
    rem_lbls := array['waiting_on_them', 'follow_up_due'];
  elsif requested_follow_up_at is not null then
    add_lbls := jsonb_build_array(jsonb_build_object('key', 'waiting_on_them'));
    rem_lbls := array['follow_up_due'];
  elsif nullif(btrim(requested_next_read), '') is not null then
    rem_lbls := array['waiting_on_them'];
  end if;

  line := coalesce(
    nullif(btrim(requested_summary), ''),
    case
      when target_stage = 'closed' then 'Flow closed card (' || coalesce(requested_close_reason, 'no_reply') || ')'
      when target_stage is not null then 'Flow moved card to ' || private.workflow_stage_name(target_stage)
      when requested_follow_up_at is not null then 'Flow scheduled wait'
      when nullif(btrim(requested_attention), '') is not null then left(btrim(requested_attention), 200)
      when nullif(btrim(requested_next_read), '') is not null then 'Flow advanced to ' || requested_next_read
      else 'Flow step complete'
    end
  );

  card := private.workflow_apply(
    card.id,
    'flow',
    coalesce(nullif(btrim(requested_node_id), ''), 'advance'),
    line,
    'flow',
    move_to => target_stage,
    add_labels => add_lbls,
    remove_labels => rem_lbls,
    next_read => coalesce(requested_next_read, ''),
    discard => (target_stage is not null),
    follow_up => requested_follow_up_at,
    clear_follow_up => coalesce(requested_clear_follow_up, false) or (requested_follow_up_at is null and target_stage is null and nullif(btrim(requested_next_read), '') is not null)
  );

  update public.workflow_cards
  set
    flow_node_id = case
      when target_stage is not null and target_stage <> card.stage then null
      when target_stage in ('booked', 'proposal_sent', 'job_won', 'closed') then null
      else nullif(btrim(requested_node_id), '')
    end,
    updated_at = now()
  where id = card.id;

  return jsonb_build_object('cardId', card.id, 'stage', card.stage, 'flowNodeId', nullif(btrim(requested_node_id), ''));
end
$function$;

revoke all on function public.workflow_apply_flow_step(uuid, text, text, timestamptz, boolean, text, text, text, text) from public, anon;
grant execute on function public.workflow_apply_flow_step(uuid, text, text, timestamptz, boolean, text, text, text, text) to authenticated, service_role;

-- Wait timers that elapsed now hand off strictly to the Flow engine ('flow_wait').
-- No hardcoded follow_up_max auto-close, no blind 'follow_up' read outside the Flow.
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
    select * from public.workflow_cards
    where stage in ('maybe', 'cold', 'warm') and follow_up_at <= now()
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
      -- Legacy card with no Flow wait node: clear the stale timer without taking hidden action.
      update public.workflow_cards
      set follow_up_at = null, updated_at = now()
      where id = card.id;
    end if;
    moved := moved + 1;
  end loop;
  return moved;
end
$function$;

-- Patch existing functions so nothing runs hidden timers outside the Flow graph.
do $patch$
declare
  body text;
  old_piece text;
  new_piece text;
begin
  -- 1. workflow_send_text: remove hardcoded next-morning / AI follow-up timer (Flow engine advances on text_sent).
  body := pg_get_functiondef('public.workflow_send_text(uuid,text,text,text,text,text,boolean,boolean,text,text)'::regprocedure);
  old_piece := 'follow_up => greatest(private.workflow_follow_up_time(company, recommended), private.workflow_next_morning(company))';
  new_piece := 'clear_follow_up => true';
  if position(old_piece in body) = 0 then
    raise exception 'workflow_send_text changed (follow_up)';
  end if;
  execute replace(body, old_piece, new_piece);

  -- 2. workflow_save_read: never write hidden follow_up_at from AI JSON; store flow_node_id when provided.
  body := pg_get_functiondef('public.workflow_save_read(uuid,text,jsonb)'::regprocedure);
  old_piece := '    follow_up_at = case when rec_kind = ''none'' and nullif(requested_read ->> ''followUpAt'', '''') is not null
      then greatest((requested_read ->> ''followUpAt'')::timestamptz, now() + interval ''30 minutes'') else follow_up_at end,';
  new_piece := '    flow_node_id = coalesce(nullif(requested_read ->> ''flowNodeId'', ''''), flow_node_id),';
  if position(old_piece in body) = 0 then
    raise exception 'workflow_save_read changed (follow_up_at)';
  end if;
  execute replace(body, old_piece, new_piece);

  -- 3. workflow_message_arrived: outbound Quo no-answer call / text advances the Flow instead of forcing next-morning follow-up.
  body := pg_get_functiondef('private.workflow_message_arrived()'::regprocedure);
  old_piece := '        next_read => '''', discard => true,
        follow_up => greatest(coalesce(card.follow_up_at, ''-infinity''::timestamptz), private.workflow_next_morning(card.org_id)),';
  new_piece := '        next_read => case when new.channel = ''call'' then ''flow_call_no_answer'' else ''flow_text_sent'' end, discard => true,
        clear_follow_up => true,';
  if position(old_piece in body) = 0 then
    raise exception 'workflow_message_arrived changed (outbound)';
  end if;
  body := replace(body, old_piece, new_piece);

  -- Inbound reply on an open card resets flow_node_id so it enters the stage router cleanly.
  old_piece := '    update public.workflow_cards set kind = ''voicemail'' where id = card.id and what = ''voicemail'' and kind in (''missed_call'', ''call'');';
  new_piece := '    update public.workflow_cards set flow_node_id = null, kind = case when what = ''voicemail'' and kind in (''missed_call'', ''call'') then ''voicemail'' else kind end where id = card.id;';
  if position(old_piece in body) = 0 then
    raise exception 'workflow_message_arrived changed (inbound)';
  end if;
  execute replace(body, old_piece, new_piece);

  -- 4. workflow_claim_reads: claim flow_* transitions immediately without waiting 1 quiet minute.
  body := pg_get_functiondef('public.workflow_claim_reads(integer)'::regprocedure);
  old_piece := 'and w.activity_at < now() - interval ''1 minute''';
  new_piece := 'and (w.read_step in (''flow_wait'', ''flow_call_no_answer'', ''flow_text_sent'') or w.activity_at < now() - interval ''1 minute'')';
  if position(old_piece in body) = 0 then
    raise exception 'workflow_claim_reads changed';
  end if;
  execute replace(body, old_piece, new_piece);

  -- 5. Expose flowNodeId in workflow_card and workflow_board.
  body := pg_get_functiondef('public.workflow_card(uuid)'::regprocedure);
  old_piece := '''followUpAt'', card.follow_up_at,';
  new_piece := '''followUpAt'', card.follow_up_at, ''flowNodeId'', card.flow_node_id,';
  if position(old_piece in body) = 0 then
    raise exception 'workflow_card changed';
  end if;
  execute replace(body, old_piece, new_piece);

  body := pg_get_functiondef('public.workflow_board()'::regprocedure);
  old_piece := '''followUpAt'', w.follow_up_at,';
  new_piece := '''followUpAt'', w.follow_up_at, ''flowNodeId'', w.flow_node_id,';
  if position(old_piece in body) = 0 then
    raise exception 'workflow_board changed';
  end if;
  execute replace(body, old_piece, new_piece);
end
$patch$;
