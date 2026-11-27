-- Appointment workflows in the background.
--
-- 1. Drafting: a server route (app/api/workflows/draft, called every minute
--    by pg_cron) drafts the next step for New cards once they've been quiet
--    for a minute, so a suggestion is ready before anyone opens the board. It
--    uses the service role and names the company with the x-serviceflow-org
--    header, which booking_staff_org honours for the service role only (it
--    can already read and write everything). Drafting only saves a
--    suggestion; nothing is sent or booked.
-- 2. Booked in DripJobs: a card moves to Booked when the shared calendar
--    (the one set to block everyone) has an upcoming "<Name> - On-Site
--    Estimate" for that customer: their exact full name, or the same street
--    address and first name.

create or replace function public.booking_staff_org()
 returns uuid
 language plpgsql
 stable security definer
 set search_path to ''
as $function$
declare
  company uuid;
begin
  -- The background drafter: the service role acting for one company.
  if coalesce(current_setting('request.jwt.claims', true), '') <> ''
    and current_setting('request.jwt.claims', true)::jsonb ->> 'role' = 'service_role' then
    company := nullif(coalesce(current_setting('request.headers', true), '{}')::jsonb ->> 'x-serviceflow-org', '')::uuid;
    if company is not null and exists (select 1 from public.organizations o where o.id = company) then
      return company;
    end if;
  end if;
  company := private.home_org_id();
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can book appointments.' using errcode = '42501';
  end if;
  return company;
end
$function$;

alter table public.workflow_cards add column if not exists draft_claimed_at timestamptz;

-- Cards to draft: New, no suggestion, quiet for a minute, and not tried since
-- their last activity (or tried over 30 minutes ago and still empty).
create or replace function public.workflow_claim_drafts(requested_limit integer default 3)
 returns table (id uuid, org_id uuid)
 language plpgsql
 security definer
 set search_path to ''
as $function$
begin
  return query
  with due as (
    select w.id from public.workflow_cards w
    where w.stage in ('new', 'communication') and w.suggestion is null
      and w.activity_at < now() - interval '1 minute'
      and exists (select 1 from private.workflow_settings s where s.org_id = w.org_id and btrim(coalesce(s.prompt, '')) <> '')
      and (w.draft_claimed_at is null or w.draft_claimed_at < w.activity_at or w.draft_claimed_at < now() - interval '30 minutes')
    order by w.activity_at
    limit greatest(1, least(coalesce(requested_limit, 3), 10))
    for update skip locked)
  update public.workflow_cards w set draft_claimed_at = now()
  from due where w.id = due.id
  returning w.id, w.org_id;
end
$function$;

revoke all on function public.workflow_claim_drafts(integer) from public, anon, authenticated;
grant execute on function public.workflow_claim_drafts(integer) to service_role;

-- "Dawn O’Connor" and "dawn o'connor" are the same name.
create or replace function private.workflow_name_key(value text)
 returns text
 language sql
 immutable
 set search_path to ''
as $function$
  select nullif(regexp_replace(lower(btrim(replace(replace(coalesce(value, ''), '’', ''''), '‘', ''''))), '\s+', ' ', 'g'), '')
$function$;

-- "1246 Main Ave, Springfield" -> "1246 main"; "12 D Oak Ave" -> "12 oak".
create or replace function private.workflow_street_key(value text)
 returns text
 language sql
 immutable
 set search_path to ''
as $function$
  select (regexp_match(lower(coalesce(value, '')), '^\s*(\d+)\s+(?:[a-z]\s+)?([a-z][a-z.''-]+)'))[1]
    || ' ' || (regexp_match(lower(coalesce(value, '')), '^\s*(\d+)\s+(?:[a-z]\s+)?([a-z][a-z.''-]+)'))[2]
$function$;

create or replace function private.workflow_booked_on_calendar()
 returns integer
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  hit record;
  moved integer := 0;
begin
  for hit in
    select distinct on (w.id) w.id, w.org_id, b.starts_at,
      coalesce((select timezone from public.organizations o where o.id = w.org_id), 'America/Toronto') as zone
    from public.workflow_cards w
    left join public.leads l on l.id = w.lead_id
    left join public.conversations cv on cv.id = w.conversation_id
    left join public.contacts c on c.id = coalesce(l.contact_id, cv.contact_id)
    left join public.project_directory d on d.id = w.lead_id
    join private.calendar_connections cc on cc.org_id = w.org_id and cc.status = 'connected' and cc.blocks_everyone
    join private.calendar_busy b on b.user_id = cc.user_id
    where w.stage not in ('booked', 'closed')
      and b.starts_at > now()
      and b.title ~* '\s-\s*On-Site Estimate\s*$'
      and private.workflow_name_key(c.name) is not null
      and (
        -- Their exact full name (first and last).
        (position(' ' in private.workflow_name_key(c.name)) > 0
          and private.workflow_name_key(regexp_replace(b.title, '\s-\s*On-Site Estimate\s*$', '', 'i')) = private.workflow_name_key(c.name))
        -- Or the same street address and the same first name.
        or (private.workflow_street_key(b.location) is not null
          and private.workflow_street_key(b.location) in (
            private.workflow_street_key(w.address_check ->> 'formatted'),
            private.workflow_street_key(d.address),
            private.workflow_street_key(l.address))
          and split_part(private.workflow_name_key(regexp_replace(b.title, '\s-\s*On-Site Estimate\s*$', '', 'i')), ' ', 1)
            = split_part(private.workflow_name_key(c.name), ' ', 1)))
    order by w.id, b.starts_at
  loop
    update public.workflow_cards set stage = 'booked', suggestion = null, suggested_at = null, follow_up_at = null,
      reason = 'Booked in DripJobs', updated_at = now()
    where id = hit.id and stage not in ('booked', 'closed');
    if found then
      perform private.workflow_log(hit.id, hit.org_id, 'booked',
        to_char(hit.starts_at at time zone hit.zone, 'FMDay, FMMonth FMDD "at" FMHH12:MI AM') || ' in DripJobs');
      moved := moved + 1;
    end if;
  end loop;
  return moved;
end
$function$;

revoke all on function private.workflow_booked_on_calendar() from public, anon, authenticated;

-- The shared calendar is read every 10 minutes; check a little more often.
-- Optional schedule moved to supabase/optional/automation.sql
