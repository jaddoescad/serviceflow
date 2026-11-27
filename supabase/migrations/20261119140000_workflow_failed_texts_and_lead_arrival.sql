-- Two fixes to "waiting for a reply" and what the card shows.
--
-- 1. A lead is waiting on us from when their request came in (the deal's
--    captured_at), not from when its card appeared on the board: a card made
--    later (DripJobs adding an old lead) isn't a new request.
-- 2. A text or email that failed (Quo refused it) shows on the card as not
--    sent, with Quo's reason, so nobody thinks the customer got it. It never
--    counted as answering them, and still doesn't.

do $patch$
declare
  body text;
  old_text text;
begin
  body := pg_get_functiondef('private.workflow_unanswered_since(public.workflow_cards)'::regprocedure);
  old_text := 'case when card.kind = ''lead'' then card.created_at end';
  if position(old_text in body) = 0 then raise exception 'workflow_unanswered_since changed'; end if;
  body := replace(body, old_text,
    'case when card.kind = ''lead'' then coalesce((select l.captured_at from public.leads l where l.id = card.lead_id), card.created_at) end');
  execute body;
end
$patch$;

do $patch$
declare
  body text;
  pieces text[][] := array[
    array['''attachments'', m.attachments, ''scheduled'', m.scheduled)',
          '''attachments'', m.attachments, ''scheduled'', m.scheduled, ''failed'', m.failed, ''error'', m.error)'],
    array['and o.scheduled_for > now()) as scheduled',
          'and o.scheduled_for > now()) as scheduled, o.status = ''failed'' as failed, nullif(btrim(o.error), '''') as error'],
    array['false
            from public.conversation_messages cm where cm.conversation_id = any(threads)',
          'false, false, null::text
            from public.conversation_messages cm where cm.conversation_id = any(threads)']];
  i integer;
begin
  body := pg_get_functiondef('public.workflow_card(uuid)'::regprocedure);
  for i in 1 .. array_length(pieces, 1) loop
    if (char_length(body) - char_length(replace(body, pieces[i][1], ''))) / char_length(pieces[i][1]) <> 1 then
      raise exception 'workflow_card changed (piece %)', i;
    end if;
    body := replace(body, pieces[i][1], pieces[i][2]);
  end loop;
  execute body;
end
$patch$;
