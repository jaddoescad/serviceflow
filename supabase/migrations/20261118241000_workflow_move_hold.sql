-- Move a time we're holding for a customer (texted, not booked yet) to
-- another open time: "Tuesday 11:15" becomes "Tuesday 11:30". It stays held
-- for them as long as before, and Asmaa offers the new time from then on.

create or replace function public.workflow_move_hold(requested_card uuid, from_person uuid, from_starts_at timestamptz,
  requested_person uuid, requested_starts_at timestamptz)
 returns jsonb
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
  zone text := coalesce((select timezone from public.organizations where id = company), 'America/Toronto');
  card public.workflow_cards%rowtype;
  who text;
begin
  select * into card from public.workflow_cards where id = requested_card and org_id = company for update;
  if not found then
    raise exception 'That card is gone.' using errcode = 'P0002';
  end if;
  if card.stage in ('booked', 'closed') then
    raise exception 'This card isn''t holding a time any more.' using errcode = '22023';
  end if;
  if requested_starts_at <= now() then
    raise exception 'Pick a time that hasn''t passed.' using errcode = '22023';
  end if;
  -- Someone on the team who takes bookings.
  select p ->> 'name' into who from jsonb_array_elements(public.workflow_people()) p where p ->> 'id' = requested_person::text;
  if who is null then
    raise exception 'Pick someone from your team.' using errcode = '22023';
  end if;
  if not exists (
    select 1 from jsonb_array_elements(coalesce(card.offered, '[]'::jsonb)) t
    where t ->> 'personId' = from_person::text and (t ->> 'startsAt')::timestamptz = from_starts_at and not (t ? 'releasedAt')
  ) then
    raise exception 'That time isn''t held for them any more.' using errcode = '22023';
  end if;

  update public.workflow_cards set offered = (
      select jsonb_agg(case
          when t ->> 'personId' = from_person::text and (t ->> 'startsAt')::timestamptz = from_starts_at and not (t ? 'releasedAt')
          then t || jsonb_build_object('personId', requested_person, 'person', who, 'startsAt', requested_starts_at)
          else t end order by n)
      from jsonb_array_elements(card.offered) with ordinality as x(t, n)),
    updated_at = now()
  where id = card.id;
  perform private.workflow_log(card.id, company, 'moved_hold',
    left('Moved the held time to ' || to_char(requested_starts_at at time zone zone, 'FMDay, FMMonth FMDD "at" FMHH12:MI AM')
      || coalesce(' with ' || who, ''), 500));
  return jsonb_build_object('cardId', card.id);
end
$function$;
revoke all on function public.workflow_move_hold(uuid, uuid, timestamptz, uuid, timestamptz) from public, anon;
grant execute on function public.workflow_move_hold(uuid, uuid, timestamptz, uuid, timestamptz) to authenticated;
