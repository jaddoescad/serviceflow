-- Don't move a Cold lead to Warm leads when an outbound call hits voicemail or a call screener.
-- Wait until Quo's transcript arrives and after_call confirms a real human answered.

do $patch$
declare
  body text;
  old_piece text;
  new_piece text;
begin
  -- 1. workflow_message_arrived: keep Cold cards in Cold until after_call reads the transcript.
  body := pg_get_functiondef('private.workflow_message_arrived()'::regprocedure);
  old_piece := '    elsif answered then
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
  new_piece := '    elsif answered then
      perform private.workflow_apply(card.id, ''land_team'', ''answered_call'',
        case when card.stage = ''cold''
          then ''We called them from Quo: waiting for transcript to confirm if they picked up''
          else ''We called them from Quo: Asmaa reads the call'' end,
        signal_kind,
        remove_labels => array[''waiting_on_them'', ''follow_up_due''],
        next_read => case when card.stage = ''maybe'' then ''sort'' else ''after_call'' end,
        discard => true, clear_follow_up => true, seen_at => new.received_at);';
  if position(old_piece in body) = 0 then
    raise exception 'workflow_message_arrived changed (answered)';
  end if;
  execute replace(body, old_piece, new_piece);

  -- 2. workflow_save_read: move Cold -> Warm after_call ONLY when a real human answered (not voicemail).
  body := pg_get_functiondef('public.workflow_save_read(uuid,text,jsonb)'::regprocedure);
  old_piece := '  if rec_kind in (''text'', ''book'') then';
  new_piece := '  if requested_step = ''after_call'' and card.stage = ''cold'' then
    if coalesce((requested_read ->> ''callReachedHuman'')::boolean, false) then
      card := private.workflow_apply(card.id, ''rule_call'', ''reached_human'',
        ''They picked up the call: moved to Warm leads'', null, move_to => ''warm'');
      update public.workflow_cards set flow_node_id = null, updated_at = now() where id = card.id;
    elsif (requested_read ? ''callReachedHuman'') then
      perform private.workflow_trace(company, card.id, card.conversation_id, null, ''rule_call'', ''voicemail'',
        ''Call went to voicemail: staying in Cold leads'');
    end if;
  end if;
  if rec_kind in (''text'', ''book'') then';
  if position(old_piece in body) = 0 then
    raise exception 'workflow_save_read changed (after_call)';
  end if;
  execute replace(body, old_piece, new_piece);
end
$patch$;

-- 3. Move Simone Jess back to Cold leads (her 11:56 AM call went straight to voicemail;
--    first text went out at 11:59 AM, so Cold Morning flow waits 3 hours -> 2:59 PM today for Afternoon call).
update public.workflow_cards
set
  stage = 'cold',
  flow_node_id = 'cold_wait_1',
  follow_up_at = '2026-11-24 14:59:43-05'::timestamptz,
  updated_at = now()
where id = '8789d261-f75a-4f38-9a08-3acb7ef78df3'
  and stage = 'warm';

insert into public.workflow_trail (org_id, card_id, conversation_id, step, check_key, actor, from_stage, to_stage, summary)
select org_id, id, conversation_id, 'rule_call', 'voicemail', 'rule', 'warm', 'cold',
  '11:56 AM call went to voicemail: returned to Cold leads (Wait 3 hours for afternoon call)'
from public.workflow_cards
where id = '8789d261-f75a-4f38-9a08-3acb7ef78df3';
