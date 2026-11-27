-- Do not light a card up blue (add `reply_ready`) when a follow-up draft is created early
-- while the card is still `waiting_on_them` on a future `follow_up_at` timer.
-- Once `follow_up_at` actually elapses (or on inbound replies / bookings), `reply_ready` is added as normal.

do $patch$
declare
  body text;
  old_piece text;
  new_piece text;
begin
  body := pg_get_functiondef('public.workflow_save_read(uuid,text,jsonb)'::regprocedure);
  old_piece := '  if rec_kind in (''text'', ''book'') then
    perform private.workflow_apply(card.id, ''rule_labels'', rec_kind,
      case when rec_kind = ''book'' then ''A booking to approve: Ready to book'' else ''A text to approve: Reply ready'' end, null,
      add_labels => jsonb_build_array(jsonb_build_object(''key'', case when rec_kind = ''book'' then ''ready_to_book'' else ''reply_ready'' end)));
  end if;';
  new_piece := '  if rec_kind in (''text'', ''book'') then
    if rec_kind = ''book'' or not (
      card.follow_up_at is not null
      and card.follow_up_at > now()
      and exists (
        select 1 from jsonb_array_elements(card.labels) l where l ->> ''key'' = ''waiting_on_them''
      )
    ) then
      perform private.workflow_apply(card.id, ''rule_labels'', rec_kind,
        case when rec_kind = ''book'' then ''A booking to approve: Ready to book'' else ''A text to approve: Reply ready'' end, null,
        add_labels => jsonb_build_array(jsonb_build_object(''key'', case when rec_kind = ''book'' then ''ready_to_book'' else ''reply_ready'' end)));
    end if;
  end if;';
  if position(old_piece in body) = 0 then
    raise exception 'workflow_save_read changed (early reply_ready guard)';
  end if;
  execute replace(body, old_piece, new_piece);
end
$patch$;
