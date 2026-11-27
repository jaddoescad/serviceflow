-- Keep Cold lead follow_up_at and waiting_on_them intact when an outbound call ends from Quo.
-- Only clear them inside workflow_save_read once after_call confirms a real human picked up.

do $patch$
declare
  body text;
  old_piece text;
  new_piece text;
begin
  -- 1. workflow_message_arrived: on Cold leads, outbound calls (answered/voicemail or no-answer)
  --    never wipe follow_up_at or waiting_on_them.
  body := pg_get_functiondef('private.workflow_message_arrived()'::regprocedure);
  old_piece := '    elsif answered then
      perform private.workflow_apply(card.id, ''land_team'', ''answered_call'',
        case when card.stage = ''cold''
          then ''We called them from Quo: waiting for transcript to confirm if they picked up''
          else ''We called them from Quo: Asmaa reads the call'' end,
        signal_kind,
        remove_labels => array[''waiting_on_them'', ''follow_up_due''],
        next_read => case when card.stage = ''maybe'' then ''sort'' else ''after_call'' end,
        discard => true, clear_follow_up => true, seen_at => new.received_at);
    else
      perform private.workflow_apply(card.id, ''land_team'', case new.channel when ''sms'' then ''texted'' when ''email'' then ''emailed'' else ''no_answer'' end,
        case when new.channel = ''email'' then ''We emailed them from Gmail: waiting on them''
          when new.channel = ''sms'' then ''We texted them from Quo: waiting on them''
          else ''We called them from Quo, no answer: waiting on them'' end,
        signal_kind, add_labels => ''[{"key": "waiting_on_them"}]''::jsonb, remove_labels => array[''follow_up_due''],
        next_read => case when new.channel = ''call'' then ''flow_call_no_answer'' else ''flow_text_sent'' end, discard => true,
        clear_follow_up => true,
        seen_at => new.received_at);';

  new_piece := '    elsif answered then
      perform private.workflow_apply(card.id, ''land_team'', ''answered_call'',
        case when card.stage = ''cold''
          then ''We called them from Quo: waiting for transcript to confirm if they picked up''
          else ''We called them from Quo: Asmaa reads the call'' end,
        signal_kind,
        remove_labels => case when card.stage = ''cold'' then array[]::text[] else array[''waiting_on_them'', ''follow_up_due''] end,
        next_read => case when card.stage = ''maybe'' then ''sort'' else ''after_call'' end,
        discard => (card.stage <> ''cold''),
        clear_follow_up => (card.stage <> ''cold''),
        seen_at => new.received_at);
    elsif new.channel = ''call'' and card.stage = ''cold'' then
      perform private.workflow_apply(card.id, ''land_team'', ''no_answer'',
        ''We called them from Quo, no answer: keeping Cold text schedule'',
        signal_kind,
        seen_at => new.received_at);
    else
      perform private.workflow_apply(card.id, ''land_team'', case new.channel when ''sms'' then ''texted'' when ''email'' then ''emailed'' else ''no_answer'' end,
        case when new.channel = ''email'' then ''We emailed them from Gmail: waiting on them''
          when new.channel = ''sms'' then ''We texted them from Quo: waiting on them''
          else ''We called them from Quo, no answer: waiting on them'' end,
        signal_kind, add_labels => ''[{"key": "waiting_on_them"}]''::jsonb, remove_labels => array[''follow_up_due''],
        next_read => case when new.channel = ''call'' then ''flow_call_no_answer'' else ''flow_text_sent'' end, discard => true,
        clear_follow_up => true,
        seen_at => new.received_at);';

  if position(old_piece in body) = 0 then
    raise exception 'workflow_message_arrived changed (cold call preserve follow_up)';
  end if;
  execute replace(body, old_piece, new_piece);

  -- 2. workflow_save_read: clear follow_up_at and waiting_on_them once after_call confirms a real human answered on Cold.
  body := pg_get_functiondef('public.workflow_save_read(uuid,text,jsonb)'::regprocedure);
  old_piece := '    if coalesce((requested_read ->> ''callReachedHuman'')::boolean, false) then
      card := private.workflow_apply(card.id, ''rule_call'', ''reached_human'',
        ''They picked up the call: moved to Warm leads'', null, move_to => ''warm'');
      update public.workflow_cards set flow_node_id = null, updated_at = now() where id = card.id;';
  new_piece := '    if coalesce((requested_read ->> ''callReachedHuman'')::boolean, false) then
      card := private.workflow_apply(card.id, ''rule_call'', ''reached_human'',
        ''They picked up the call: moved to Warm leads'', null,
        move_to => ''warm'',
        remove_labels => array[''waiting_on_them'', ''follow_up_due''],
        clear_follow_up => true);
      update public.workflow_cards set flow_node_id = null, updated_at = now() where id = card.id;';

  if position(old_piece in body) = 0 then
    raise exception 'workflow_save_read changed (reached_human clear_follow_up)';
  end if;
  execute replace(body, old_piece, new_piece);
end
$patch$;
