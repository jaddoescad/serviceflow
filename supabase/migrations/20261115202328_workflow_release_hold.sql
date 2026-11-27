-- Appointment workflows: a manager can take a time that's held for another
-- customer (offered to them by text, not answered yet). Releasing marks the
-- offered time `releasedAt` on the other customer's card, so it's no longer
-- held for them, and logs it there. If they say yes to it later, the AI
-- checks the calendar as usual and offers new times when it's gone.

alter table public.workflow_events drop constraint workflow_events_kind_check;
alter table public.workflow_events add constraint workflow_events_kind_check
  check (kind = any (array['suggested', 'needs_you', 'sent', 'booked', 'taken', 'closed', 'reopened', 'follow_up', 'released']));

-- A released time isn't held.
do $$
declare
  body text := pg_get_functiondef('public.workflow_card(uuid)'::regprocedure);
  held text := $r$and (t ->> 'startsAt')::timestamptz > now()$r$;
begin
  if (length(body) - length(replace(body, held, ''))) / length(held) <> 1 then
    raise exception 'workflow_card changed';
  end if;
  execute replace(body, held, held || $r$ and not (t ? 'releasedAt')$r$);
end
$$;

create or replace function public.workflow_release_hold(requested_card uuid, requested_person uuid, requested_starts_at timestamptz)
 returns jsonb
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
  card public.workflow_cards%rowtype;
  minutes integer := coalesce((select appointment_minutes from private.workflow_settings where org_id = company), 60);
  zone text := coalesce((select timezone from public.organizations where id = company), 'America/Toronto');
  taker text;
  other record;
  names text[] := '{}';
begin
  select * into card from public.workflow_cards where id = requested_card and org_id = company;
  if not found then
    raise exception 'That card is gone.' using errcode = 'P0002';
  end if;
  taker := coalesce((
    select nullif(btrim(c.name), '') from public.contacts c
    where c.id = coalesce((select l.contact_id from public.leads l where l.id = card.lead_id),
      (select cv.contact_id from public.conversations cv where cv.id = card.conversation_id))), 'another customer');

  -- Every other open card with a time for this person that overlaps this one.
  for other in
    select o.id, coalesce(nullif(btrim(c.name), ''), 'another customer') as name
    from public.workflow_cards o
    left join public.leads l on l.id = o.lead_id
    left join public.conversations cv on cv.id = o.conversation_id
    left join public.contacts c on c.id = coalesce(l.contact_id, cv.contact_id)
    where o.org_id = company and o.id <> card.id and o.stage not in ('booked', 'closed')
      and exists (
        select 1 from jsonb_array_elements(coalesce(o.offered, '[]'::jsonb)) t
        where t ->> 'personId' = requested_person::text and not (t ? 'releasedAt')
          and abs(extract(epoch from (t ->> 'startsAt')::timestamptz - requested_starts_at)) < minutes * 60)
    for update of o
  loop
    update public.workflow_cards o set offered = (
        select jsonb_agg(case
            when t ->> 'personId' = requested_person::text and not (t ? 'releasedAt')
              and abs(extract(epoch from (t ->> 'startsAt')::timestamptz - requested_starts_at)) < minutes * 60
            then t || jsonb_build_object('releasedAt', now(), 'releasedFor', requested_card)
            else t end order by n)
        from jsonb_array_elements(o.offered) with ordinality as x(t, n)),
      updated_at = now()
    where o.id = other.id;
    perform private.workflow_log(other.id, company, 'released',
      left(to_char(requested_starts_at at time zone zone, 'FMDay, FMMonth FMDD "at" FMHH12:MI AM') || ' went to ' || taker, 500));
    names := names || other.name;
  end loop;
  return jsonb_build_object('released', to_jsonb(names));
end
$function$;

revoke all on function public.workflow_release_hold(uuid, uuid, timestamptz) from public, anon;
grant execute on function public.workflow_release_hold(uuid, uuid, timestamptz) to authenticated;
