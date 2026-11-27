-- The focus is up to booking: only Maybe, Cold, Warm and Booked cards can be
-- "waiting for a reply" (the red halo, the top of the column and the red bar
-- on top). Proposal sent, Job won and Closed never are.

do $patch$
declare
  body text;
  old_text text;
begin
  body := pg_get_functiondef('private.workflow_unanswered_since(public.workflow_cards)'::regprocedure);
  old_text := 'select case when card.stage <> ''closed'' and theirs.at is not null';
  if position(old_text in body) = 0 then raise exception 'workflow_unanswered_since changed'; end if;
  body := replace(body, old_text,
    'select case when card.stage in (''maybe'', ''cold'', ''warm'', ''booked'') and theirs.at is not null');
  execute body;
end
$patch$;
