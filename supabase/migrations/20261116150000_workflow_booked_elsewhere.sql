-- Appointment workflows: a customer booked outside ServiceFlow (in DripJobs,
-- which lands on the shared Google Calendar as "Joanie Demers - On-Site
-- Estimate") counts as booked. A time we offered them is no longer held for
-- them, and their card lists that visit as an upcoming estimate, so the AI
-- doesn't try to book them again. A calendar event is theirs when its title
-- has their full name (first and last, at least 5 letters).

do $$
declare
  body text := pg_get_functiondef('public.workflow_card(uuid)'::regprocedure);
  held_old text := $r$and (t ->> 'startsAt')::timestamptz > now() and not (t ? 'releasedAt')$r$;
  held_new text := $r$and (t ->> 'startsAt')::timestamptz > now() and not (t ? 'releasedAt')
          -- Booked since: in ServiceFlow, or on the calendar under their name.
          and not exists (select 1 from public.appointments ha
            where ha.project_id = other.lead_id and ha.status = 'scheduled' and ha.ends_at > now())
          and not (length(btrim(coalesce(hc.name, ''))) >= 5 and position(' ' in btrim(hc.name)) > 0
            and exists (select 1 from private.calendar_busy hb
              where hb.ends_at > now() and position(lower(btrim(hc.name)) in lower(coalesce(hb.title, ''))) > 0))$r$;
  visits_old text := $r$        from public.appointments a left join public.employees e on e.id = a.assigned_to
        where a.project_id = any(deal_ids) and a.status = 'scheduled'), '[]'::jsonb),$r$;
  visits_new text := $r$        from (
          select a.starts_at, a.assigned_to as person from public.appointments a
          where a.project_id = any(deal_ids) and a.status = 'scheduled'
          union all
          -- Booked outside ServiceFlow: a calendar event with their full name in the title.
          select b.starts_at, b.user_id from private.calendar_busy b
          join private.calendar_connections cc on cc.user_id = b.user_id and cc.status = 'connected' and cc.org_id = company
          where b.ends_at > now() - interval '30 days'
            and length(btrim(coalesce(c.name, ''))) >= 5 and position(' ' in btrim(c.name)) > 0
            and position(lower(btrim(c.name)) in lower(coalesce(b.title, ''))) > 0
        ) a left join public.employees e on e.id = a.person), '[]'::jsonb),$r$;
begin
  if (length(body) - length(replace(body, held_old, ''))) / length(held_old) <> 1
    or (length(body) - length(replace(body, visits_old, ''))) / length(visits_old) <> 1 then
    raise exception 'workflow_card changed';
  end if;
  execute replace(replace(body, held_old, held_new), visits_old, visits_new);
end
$$;
