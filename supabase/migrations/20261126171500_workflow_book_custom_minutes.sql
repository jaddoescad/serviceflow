-- Support booking a custom appointment length (e.g. 70 min for 12:30 – 1:40 PM)
-- directly from the flexible single-day calendar in Appointment workflows.

create or replace function public.workflow_book(
  requested_card uuid,
  requested_person uuid,
  requested_starts_at timestamp with time zone,
  requested_name text default null::text,
  requested_address text default null::text,
  requested_email text default null::text,
  requested_request text default null::text,
  requested_phone text default null::text,
  requested_override boolean default false,
  requested_minutes integer default null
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
  minutes integer := coalesce(
    requested_minutes,
    (select appointment_minutes from private.workflow_settings where org_id = company),
    60
  );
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

drop function if exists public.workflow_book(uuid, uuid, timestamp with time zone, text, text, text, text, text, boolean);
revoke all on function public.workflow_book(uuid, uuid, timestamp with time zone, text, text, text, text, text, boolean, integer) from public, anon;
grant execute on function public.workflow_book(uuid, uuid, timestamp with time zone, text, text, text, text, text, boolean, integer) to authenticated, service_role;
