-- Appointment workflows › Flow: versioned visual flowchart graph per company.
-- Flow is the source of truth for step order, waits, retries, auto-send flags,
-- and allowed AI paths. Playbook keeps tone & wording prompts only.

create table if not exists private.workflow_flows (
  org_id uuid not null references public.organizations (id) on delete cascade,
  version integer not null check (version >= 1),
  graph jsonb not null,
  note text check (note is null or char_length(note) <= 300),
  created_by uuid references public.employees (id) on delete set null,
  created_at timestamptz not null default now(),
  primary key (org_id, version)
);
alter table private.workflow_flows enable row level security;

-- Track which flow version and node a card is currently on.
alter table public.workflow_cards
  add column if not exists flow_version integer,
  add column if not exists flow_node_id text,
  add column if not exists flow_step_entered_at timestamptz;

-- Latest published flow graph + recent version list for the current company.
create or replace function public.workflow_flow()
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
  latest private.workflow_flows%rowtype;
  versions jsonb;
begin
  select * into latest
  from private.workflow_flows
  where org_id = company
  order by version desc
  limit 1;

  if not found then
    return null;
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
    'version', f.version,
    'note', f.note,
    'at', f.created_at,
    'by', (select nullif(btrim(e.full_name), '') from public.employees e where e.id = f.created_by)
  ) order by f.version desc), '[]'::jsonb)
  into versions
  from (
    select version, note, created_at, created_by
    from private.workflow_flows
    where org_id = company
    order by version desc
    limit 30
  ) f;

  return jsonb_build_object(
    'version', latest.version,
    'note', latest.note,
    'at', latest.created_at,
    'by', (select nullif(btrim(e.full_name), '') from public.employees e where e.id = latest.created_by),
    'graph', latest.graph,
    'versions', versions
  );
end
$function$;

-- Read a specific historical flow version for preview/comparison.
create or replace function public.workflow_flow_version(requested_version integer)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
  found_row private.workflow_flows%rowtype;
begin
  select * into found_row
  from private.workflow_flows
  where org_id = company and version = requested_version;

  if not found then
    return null;
  end if;

  return jsonb_build_object(
    'version', found_row.version,
    'note', found_row.note,
    'at', found_row.created_at,
    'by', (select nullif(btrim(e.full_name), '') from public.employees e where e.id = found_row.created_by),
    'graph', found_row.graph
  );
end
$function$;

-- Save a new flow version and sync derived execution settings (auto_steps, follow_up_max).
create or replace function public.save_workflow_flow(
  requested_graph jsonb,
  requested_note text default null,
  requested_auto text[] default null,
  requested_follow_ups integer default null
)
 returns integer
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
  next_version integer;
  clean_note text := nullif(btrim(coalesce(requested_note, '')), '');
  safe_auto text[];
begin
  if not private.is_org_manager(company) then
    raise exception 'Only managers can edit Appointment workflows.' using errcode = '42501';
  end if;
  if requested_graph is null or jsonb_typeof(requested_graph) <> 'object' then
    raise exception 'Flow graph is invalid.' using errcode = '22023';
  end if;
  if clean_note is not null and char_length(clean_note) > 300 then
    raise exception 'Keep the version note under 300 characters.' using errcode = '22023';
  end if;

  select coalesce(max(version), 0) + 1 into next_version
  from private.workflow_flows
  where org_id = company;

  insert into private.workflow_flows (org_id, version, graph, note, created_by)
  values (company, next_version, requested_graph, clean_note, auth.uid());

  -- Sync derived execution knobs into workflow_settings when present.
  if requested_auto is not null then
    select coalesce(array_agg(distinct s), '{}'::text[]) into safe_auto
    from unnest(requested_auto) s
    where s in ('first_text', 'follow_up');

    update private.workflow_settings set
      auto_steps = safe_auto,
      follow_up_max = case
        when requested_follow_ups is not null and requested_follow_ups between 1 and 6 then requested_follow_ups
        else follow_up_max
      end,
      updated_by = auth.uid(),
      updated_at = now()
    where org_id = company;
  elsif requested_follow_ups is not null and requested_follow_ups between 1 and 6 then
    update private.workflow_settings set
      follow_up_max = requested_follow_ups,
      updated_by = auth.uid(),
      updated_at = now()
    where org_id = company;
  end if;

  return next_version;
end
$function$;

-- Restore an older flow version by publishing a copy as the latest version.
create or replace function public.restore_workflow_flow(requested_version integer)
 returns integer
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
  source_row private.workflow_flows%rowtype;
  next_version integer;
begin
  if not private.is_org_manager(company) then
    raise exception 'Only managers can restore Appointment workflows.' using errcode = '42501';
  end if;

  select * into source_row
  from private.workflow_flows
  where org_id = company and version = requested_version;

  if not found then
    raise exception 'That flow version does not exist.' using errcode = '22023';
  end if;

  select coalesce(max(version), 0) + 1 into next_version
  from private.workflow_flows
  where org_id = company;

  insert into private.workflow_flows (org_id, version, graph, note, created_by)
  values (company, next_version, source_row.graph, 'Restored from v' || source_row.version, auth.uid());

  return next_version;
end
$function$;

grant execute on function public.workflow_flow() to authenticated;
grant execute on function public.workflow_flow_version(integer) to authenticated;
grant execute on function public.save_workflow_flow(jsonb, text, text[], integer) to authenticated;
grant execute on function public.restore_workflow_flow(integer) to authenticated;
