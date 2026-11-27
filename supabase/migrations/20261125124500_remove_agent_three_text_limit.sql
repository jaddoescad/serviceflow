-- Remove the legacy 3-unanswered-texts cap from public.agent_send_text and public.agent_text_inquiry
-- so staff and the 5-day follow-up cadence are never blocked from sending text #4+.

do $patch$
declare
  body text;
  old_piece text;
begin
  -- 1. public.agent_send_text
  body := pg_get_functiondef('public.agent_send_text(uuid,uuid,text)'::regprocedure);
  old_piece := '  if waiting >= 3 then
    raise exception ''Three texts are already waiting for a reply. Wait for the customer, or hand the lead to a person.''
      using errcode = ''22023'';
  end if;';
  if position(old_piece in body) = 0 then
    raise exception 'agent_send_text changed (waiting >= 3)';
  end if;
  execute replace(body, old_piece, '');

  -- 2. public.agent_text_inquiry
  body := pg_get_functiondef('public.agent_text_inquiry(uuid,uuid,text)'::regprocedure);
  old_piece := '  if waiting >= 3 then
    raise exception ''Three texts are already waiting for a reply. Wait, or hand it to a person.'' using errcode = ''22023'';
  end if;';
  if position(old_piece in body) = 0 then
    raise exception 'agent_text_inquiry changed (waiting >= 3)';
  end if;
  execute replace(body, old_piece, '');
end
$patch$;
