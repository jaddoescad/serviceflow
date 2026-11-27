-- Appointment workflows: the team texting or calling a customer who already
-- has an upcoming estimate puts their card back in Booked, not Waiting (no
-- follow-ups for someone who's booked).

do $$
declare
  body text := pg_get_functiondef('private.workflow_message_arrived()'::regprocedure);
  stage_old text := $r$      stage = case when answered then 'new' else 'waiting' end,$r$;
  stage_new text := $r$      stage = case when booked then 'booked' when answered then 'new' else 'waiting' end,$r$;
  follow_old text := $r$      follow_up_at = case when answered then null$r$;
  follow_new text := $r$      follow_up_at = case when answered or booked then null$r$;
  answered_old text := $r$    answered := new.channel = 'call'$r$;
  answered_new text := $r$    booked := exists (select 1 from public.workflow_cards bw
      join public.appointments a on a.project_id = bw.lead_id
      where bw.id = existing and a.status = 'scheduled' and a.starts_at > now());
    answered := new.channel = 'call'$r$;
  declare_old text := $r$  answered boolean;$r$;
  declare_new text := $r$  answered boolean;
  booked boolean;$r$;
begin
  if position(stage_old in body) = 0 or position(follow_old in body) = 0
    or position(answered_old in body) = 0 or position(declare_old in body) = 0 then
    raise exception 'workflow_message_arrived changed';
  end if;
  execute replace(replace(replace(replace(body, stage_old, stage_new), follow_old, follow_new), answered_old, answered_new), declare_old, declare_new);
end
$$;
