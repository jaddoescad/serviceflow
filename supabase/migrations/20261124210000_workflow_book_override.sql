-- Allow authorized managers to book an override estimate time (e.g. via "Ask Asmaa":
-- "book her for Thursday at 2:30 PM") even if it overlaps calendar_busy or sits outside normal windows.
-- Normal automated / non-override bookings keep the strict calendar-free check (default false).

create or replace function public.agent_book_estimate(
  requested_org uuid,
  requested_lead uuid,
  requested_person uuid,
  requested_starts_at timestamp with time zone,
  requested_minutes integer default 60,
  requested_override boolean default false
)
 returns jsonb
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  deal public.leads%rowtype := private.agent_lead(requested_org, requested_lead, true);
  zone text := coalesce((select timezone from public.organizations where id = requested_org), 'America/Toronto');
  ends timestamptz;
  person_name text;
  place text;
  appointment uuid := extensions.gen_random_uuid();
begin
  if requested_minutes is null or requested_minutes not between 15 and 480 then
    raise exception 'Appointments run 15 minutes to 8 hours.' using errcode = '22023';
  end if;
  if requested_starts_at is null or (not coalesce(requested_override, false) and requested_starts_at < now() + interval '30 minutes') then
    raise exception 'Pick a time at least 30 minutes from now.' using errcode = '22023';
  end if;
  if requested_starts_at < now() - interval '5 minutes' then
    raise exception 'Pick a time in the future.' using errcode = '22023';
  end if;
  ends := requested_starts_at + make_interval(mins => requested_minutes);
  select coalesce(nullif(btrim(e.full_name), ''), e.email) into person_name
  from private.team_availability t
  join public.org_members m on m.org_id = t.org_id and m.user_id = t.user_id and m.is_active
  join public.employees e on e.id = t.user_id
  where t.org_id = requested_org and t.user_id = requested_person and t.takes_bookings;
  if person_name is null then
    raise exception 'That person does not take appointments. Use a person from find_times.' using errcode = '22023';
  end if;
  if exists (select 1 from public.appointments a
      where a.project_id = deal.id and a.status = 'scheduled' and a.ends_at > now()) then
    raise exception 'This lead already has an appointment booked.' using errcode = '22023';
  end if;
  -- Still free unless explicitly overridden by a manager.
  if not coalesce(requested_override, false) and (
    exists (select 1 from public.appointments a
        where a.org_id = requested_org and a.status = 'scheduled'
          and (a.assigned_to = requested_person or a.assigned_to is null)
          and a.starts_at < ends and a.ends_at > requested_starts_at)
    or exists (select 1 from private.calendar_busy b
        join private.calendar_connections c on c.user_id = b.user_id and c.status = 'connected'
        where (b.user_id = requested_person or (c.org_id = requested_org and c.blocks_everyone))
          and b.starts_at < ends and b.ends_at > requested_starts_at)
  ) then
    raise exception 'That time is no longer free for %. Get fresh times with find_times.', person_name using errcode = '22023';
  end if;

  select coalesce(nullif(btrim(d.address), ''), deal.address) into place
  from (select 1) one left join public.project_directory d on d.id = deal.id;
  perform private.set_acting_org(requested_org);
  insert into public.appointments (id, org_id, project_id, title, starts_at, ends_at, assigned_to, location,
    notes, status, kind, created_by, message_rule_ids)
  values (appointment, requested_org, deal.id, 'On-Site Estimate', requested_starts_at, ends, requested_person,
    left(place, 500),
    case when coalesce(requested_override, false) then 'Booked by manager override from Appointment workflows.' else 'Booked by the lead agent.' end,
    'scheduled', 'estimate', null,
    coalesce((select array_agg(r.id order by r.id) from public.reminder_rules r
      where r.org_id = requested_org and r.target = 'appointment' and r.is_enabled and r.checked_by_default
        and (r.appointment_kind is null or r.appointment_kind = 'estimate')), '{}'::uuid[]));
  update public.leads l set
    status = case when l.status in ('new', 'contacted') then 'estimate_scheduled' else l.status end,
    estimate_appointment_on = (requested_starts_at at time zone zone)::date,
    updated_at = now()
  where l.id = deal.id;
  perform private.queue_schedule_messages('appointment', appointment, true, false);
  return jsonb_build_object('appointmentId', appointment, 'with', person_name,
    'startsAt', requested_starts_at, 'endsAt', ends,
    'when', to_char(requested_starts_at at time zone zone, 'FMDay, FMMonth FMDD "at" FMHH12:MI AM'),
    'address', place,
    'override', coalesce(requested_override, false),
    'note', 'Booked. The customer gets the company''s usual confirmation and reminders.');
end
$function$;

-- Drop the old 5-arg overload if present so PostgREST/RPC resolves cleanly to the 6-arg version with default.
drop function if exists public.agent_book_estimate(uuid, uuid, uuid, timestamp with time zone, integer);
revoke all on function public.agent_book_estimate(uuid, uuid, uuid, timestamp with time zone, integer, boolean) from public, anon;
grant execute on function public.agent_book_estimate(uuid, uuid, uuid, timestamp with time zone, integer, boolean) to authenticated, service_role;

create or replace function public.workflow_book(
  requested_card uuid,
  requested_person uuid,
  requested_starts_at timestamp with time zone,
  requested_name text default null::text,
  requested_address text default null::text,
  requested_email text default null::text,
  requested_request text default null::text,
  requested_phone text default null::text,
  requested_override boolean default false
)
 returns jsonb
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
  card public.workflow_cards%rowtype;
  booked jsonb;
  missing text[];
  minutes integer := coalesce((select appointment_minutes from private.workflow_settings where org_id = company), 60);
  is_override boolean := coalesce(requested_override, false);
begin
  select * into card from public.workflow_cards where id = requested_card and org_id = company for update;
  if not found then
    raise exception 'That card is gone.' using errcode = 'P0002';
  end if;
  if card.stage not in ('maybe', 'cold', 'warm') then
    raise exception 'This card is in %: it can''t be booked from here.', private.workflow_stage_name(card.stage) using errcode = '22023';
  end if;
  if card.lead_id is null then
    raise exception 'Create the lead first.' using errcode = '22023';
  end if;
  card := private.workflow_lead(company, card, requested_name, requested_address, requested_email, requested_request, true, requested_phone);
  missing := private.workflow_missing(card);
  if cardinality(missing) > 0 then
    raise exception 'Before booking we need their %. Ask them first.', array_to_string(missing, ', ') using errcode = '22023';
  end if;
  -- The manager's line below records the booking (workflow_appointment_booked skips it).
  perform set_config('serviceflow.workflow_booking', 'on', true);
  booked := public.agent_book_estimate(company, card.lead_id, requested_person, requested_starts_at, minutes, is_override);
  perform set_config('serviceflow.workflow_booking', '', true);
  update public.appointments set created_by = auth.uid(),
    notes = case when is_override then 'Booked from Appointment workflows (manager override).' else 'Booked from Appointment workflows.' end
  where id = (booked ->> 'appointmentId')::uuid;
  perform private.workflow_apply(card.id, 'manager', 'booked',
    'Booked ' || (booked ->> 'when') || ' with ' || (booked ->> 'with') || case when is_override then ' (override)' else '' end,
    'manager', move_to => 'booked', actor_kind => 'manager');
  return booked;
end
$function$;

drop function if exists public.workflow_book(uuid, uuid, timestamp with time zone, text, text, text, text, text);
revoke all on function public.workflow_book(uuid, uuid, timestamp with time zone, text, text, text, text, text, boolean) from public, anon;
grant execute on function public.workflow_book(uuid, uuid, timestamp with time zone, text, text, text, text, text, boolean) to authenticated, service_role;
