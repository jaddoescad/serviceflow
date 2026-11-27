-- A first text can ask about a day before offering the time ("Would you have
-- some availability on Wednesday?"). The offered time keeps `dayOnly`, so the
-- AI knows they haven't seen the exact time and address yet.
create or replace function public.workflow_save_offered(requested_card uuid, requested_offered jsonb)
 returns void
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
begin
  if jsonb_typeof(requested_offered) is distinct from 'array' or jsonb_array_length(requested_offered) > 6 then
    raise exception 'Offered times must be a short list.' using errcode = '22023';
  end if;
  update public.workflow_cards set
    offered = (
      select coalesce(jsonb_agg(jsonb_build_object(
          'personId', t ->> 'personId', 'person', left(t ->> 'person', 120),
          'startsAt', (t ->> 'startsAt')::timestamptz, 'sentAt', now())
          || case when (t ->> 'dayOnly')::boolean then jsonb_build_object('dayOnly', true) else '{}'::jsonb end), '[]'::jsonb)
      from jsonb_array_elements(requested_offered) t
      where (t ->> 'personId') is not null and (t ->> 'startsAt') is not null),
    updated_at = now()
  where id = requested_card and org_id = company;
  if not found then
    raise exception 'That card is gone.' using errcode = 'P0002';
  end if;
end
$function$;
