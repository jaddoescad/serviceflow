-- Allow workflow_release_hold to also remove a hold on the card itself when
-- `include_self` is true, while keeping the default (other cards only) unchanged.

create or replace function public.workflow_release_hold(
  requested_card uuid,
  requested_person uuid,
  requested_starts_at timestamptz,
  include_self boolean default false
)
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

  for other in
    select o.id, coalesce(nullif(btrim(c.name), ''), 'another customer') as name
    from public.workflow_cards o
    left join public.leads l on l.id = o.lead_id
    left join public.conversations cv on cv.id = o.conversation_id
    left join public.contacts c on c.id = coalesce(l.contact_id, cv.contact_id)
    where o.org_id = company
      and (include_self or o.id <> card.id)
      and o.stage not in ('booked', 'closed')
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
      case when other.id = card.id
        then left('Removed hold on ' || to_char(requested_starts_at at time zone zone, 'FMDay, FMMonth FMDD "at" FMHH12:MI AM'), 500)
        else left(to_char(requested_starts_at at time zone zone, 'FMDay, FMMonth FMDD "at" FMHH12:MI AM') || ' went to ' || taker, 500)
      end);
    names := names || other.name;
  end loop;
  return jsonb_build_object('released', to_jsonb(names));
end
$function$;

drop function if exists public.workflow_release_hold(uuid, uuid, timestamptz);
revoke all on function public.workflow_release_hold(uuid, uuid, timestamptz, boolean) from public, anon;
grant execute on function public.workflow_release_hold(uuid, uuid, timestamptz, boolean) to authenticated;
