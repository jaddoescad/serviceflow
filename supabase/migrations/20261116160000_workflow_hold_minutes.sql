-- Appointment workflows: how long a time we texted someone stays held for
-- them is a setting (Settings › Estimate length and follow-ups), 1 hour by
-- default instead of 24. 0 turns holding off.

alter table private.workflow_settings
  add column if not exists hold_minutes integer not null default 60
  constraint workflow_settings_hold_minutes_check check (hold_minutes between 0 and 4320);

drop function if exists public.save_workflow_settings(text, jsonb, integer, integer);

create function public.save_workflow_settings(
  requested_prompt text,
  requested_skills jsonb,
  requested_minutes integer,
  requested_follow_ups integer default null,
  requested_hold_minutes integer default null)
 returns void
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
  cleaned jsonb;
begin
  if jsonb_typeof(requested_skills) <> 'array' or jsonb_array_length(requested_skills) > 30 then
    raise exception 'Up to 30 skills.' using errcode = '22023';
  end if;
  if requested_follow_ups is not null and requested_follow_ups not between 1 and 6 then
    raise exception 'Follow-ups must be between 1 and 6.' using errcode = '22023';
  end if;
  if requested_hold_minutes is not null and requested_hold_minutes not between 0 and 4320 then
    raise exception 'Hold offered times for up to 3 days.' using errcode = '22023';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object('title', left(btrim(s ->> 'title'), 80), 'prompt', left(btrim(s ->> 'prompt'), 4000))), '[]'::jsonb)
  into cleaned
  from jsonb_array_elements(requested_skills) s
  where nullif(btrim(s ->> 'title'), '') is not null or nullif(btrim(s ->> 'prompt'), '') is not null;
  insert into private.workflow_settings (org_id, prompt, skills, appointment_minutes, follow_up_max, hold_minutes, updated_by, updated_at)
  values (company, left(coalesce(requested_prompt, ''), 20000), cleaned, coalesce(requested_minutes, 60),
    coalesce(requested_follow_ups, 3), coalesce(requested_hold_minutes, 60), auth.uid(), now())
  on conflict (org_id) do update set prompt = excluded.prompt, skills = excluded.skills,
    appointment_minutes = excluded.appointment_minutes,
    follow_up_max = coalesce(requested_follow_ups, private.workflow_settings.follow_up_max),
    hold_minutes = coalesce(requested_hold_minutes, private.workflow_settings.hold_minutes),
    updated_by = excluded.updated_by, updated_at = now();
end
$function$;

revoke all on function public.save_workflow_settings(text, jsonb, integer, integer, integer) from public, anon;
grant execute on function public.save_workflow_settings(text, jsonb, integer, integer, integer) to authenticated;

create or replace function public.get_workflow_settings()
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
  settings private.workflow_settings%rowtype;
begin
  select * into settings from private.workflow_settings where org_id = company;
  return jsonb_build_object('prompt', coalesce(settings.prompt, ''), 'skills', coalesce(settings.skills, '[]'::jsonb),
    'minutes', coalesce(settings.appointment_minutes, 60), 'followUpMax', coalesce(settings.follow_up_max, 3),
    'holdMinutes', coalesce(settings.hold_minutes, 60),
    'area', settings.service_area, 'people', public.workflow_people());
end
$function$;

-- Held for hold_minutes after the text went out, and the card says how long.
do $$
declare
  body text := pg_get_functiondef('public.workflow_card(uuid)'::regprocedure);
  held_old text := $r$other.updated_at) > now() - interval '24 hours'$r$;
  held_new text := $r$other.updated_at) > now() - make_interval(mins => coalesce(settings.hold_minutes, 60))$r$;
  settings_old text := $r$'minutes', coalesce(settings.appointment_minutes, 60), 'area', settings.service_area),$r$;
  settings_new text := $r$'minutes', coalesce(settings.appointment_minutes, 60), 'area', settings.service_area,
        'holdMinutes', coalesce(settings.hold_minutes, 60)),$r$;
begin
  if (length(body) - length(replace(body, held_old, ''))) / length(held_old) <> 1
    or (length(body) - length(replace(body, settings_old, ''))) / length(settings_old) <> 1 then
    raise exception 'workflow_card changed';
  end if;
  execute replace(replace(body, held_old, held_new), settings_old, settings_new);
end
$$;
