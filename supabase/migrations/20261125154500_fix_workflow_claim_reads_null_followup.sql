-- Fix SQL three-valued NULL bug in public.workflow_claim_reads:
-- `not (w.read_step = 'follow_up' and w.follow_up_at > now())` evaluated to NULL when follow_up_at IS NULL,
-- causing queued follow_up cards with follow_up_at = NULL to stay stuck on "Asmaa is reading..." forever.

do $patch$
declare
  body text;
  old_piece text;
  new_piece text;
begin
  body := pg_get_functiondef('public.workflow_claim_reads(integer)'::regprocedure);
  old_piece := 'and not (w.read_step = ''follow_up'' and w.follow_up_at > now())';
  new_piece := 'and not (w.read_step = ''follow_up'' and w.follow_up_at is not null and w.follow_up_at > now())';
  if position(old_piece in body) = 0 then
    raise exception 'workflow_claim_reads changed (follow_up_at null guard)';
  end if;
  execute replace(body, old_piece, new_piece);
end
$patch$;
