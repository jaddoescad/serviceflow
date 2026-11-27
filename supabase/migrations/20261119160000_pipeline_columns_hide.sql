-- A column that is the only one for its status is where ServiceFlow puts
-- deals or jobs by status (a new lead, a booked estimate), so it can be
-- hidden, not deleted. A hidden column stays off the board while it is empty
-- and shows again when a card is in it. Extra and plain columns still delete.

alter table public.pipeline_stages add column hidden boolean not null default false;

create or replace function public.set_pipeline_stage_hidden(requested_id uuid, requested_hidden boolean)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  stage public.pipeline_stages%rowtype;
begin
  select * into stage from public.pipeline_stages where id = requested_id for update;
  if not found or not private.is_org_manager(stage.org_id) then
    raise exception 'Only managers can edit the pipeline.' using errcode = '42501';
  end if;
  update public.pipeline_stages set hidden = coalesce(requested_hidden, false), updated_at = now()
  where id = stage.id;
end
$$;

revoke all on function public.set_pipeline_stage_hidden(uuid, boolean) from public, anon;
grant execute on function public.set_pipeline_stage_hidden(uuid, boolean) to authenticated;

create or replace function public.delete_pipeline_stage(requested_id uuid)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  stage public.pipeline_stages%rowtype;
begin
  select * into stage from public.pipeline_stages where id = requested_id for update;
  if not found or not private.is_org_manager(stage.org_id) then
    raise exception 'Only managers can edit the pipeline.' using errcode = '42501';
  end if;
  if exists (select 1 from public.pipeline_placements where stage_id = stage.id) then
    raise exception 'Move the cards out of "%" first.', stage.name using errcode = '22023';
  end if;
  if stage.record_status is not null and not exists (
      select 1 from public.pipeline_stages where org_id = stage.org_id and pipeline = stage.pipeline
        and id <> stage.id and record_status = stage.record_status) then
    raise exception '"%" is the only column for its status. Hide it instead.', stage.name using errcode = '22023';
  end if;
  delete from public.pipeline_stages where id = stage.id;
end
$$;

-- The board says which columns are hidden. Only that one line changes.
do $$
declare
  anchor constant text := '''dripsEnabled'', s.drips_enabled,';
  source text := pg_get_functiondef('public.get_pipeline_board(text, boolean, boolean)'::regprocedure);
begin
  if position(anchor in source) = 0 then
    raise exception 'get_pipeline_board changed; update this migration.';
  end if;
  if position('''hidden'', s.hidden' in source) = 0 then
    execute replace(source, anchor, anchor || ' ''hidden'', s.hidden,');
  end if;
end
$$;

notify pgrst, 'reload schema';
