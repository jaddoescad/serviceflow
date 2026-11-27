-- A new form lead nobody has answered is waiting on us, like a text we
-- haven't replied to: the card gets the red halo, goes to the top of its
-- column and shows "New lead · 5 min" until we text, call or email them.

do $patch$
declare
  body text;
  old_text text;
begin
  body := pg_get_functiondef('private.workflow_unanswered_since(public.workflow_cards)'::regprocedure);
  old_text := '    select max(m.received_at) as at from public.conversation_messages m, convs';
  if position(old_text in body) = 0 then raise exception 'workflow_unanswered_since changed'; end if;
  body := replace(body, old_text,
    '    select greatest(max(m.received_at), case when card.kind = ''lead'' then card.created_at end) as at
    from public.conversation_messages m, convs');
  execute body;
end
$patch$;
