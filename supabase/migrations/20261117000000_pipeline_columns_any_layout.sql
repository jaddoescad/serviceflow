-- Every business lays out its pipeline its own way: any column can be deleted
-- or count as something else, as long as no card was put in it by hand and
-- the board keeps one column for open deals or jobs. A card whose status has
-- no column of its own sits in the column of the nearest status (the earlier
-- one first); lost deals and completed jobs with no column leave the board.
begin;

create or replace function private.derived_pipeline_stage(
  company uuid, requested_pipeline text, record_status text, raw_stage text, prefer_last boolean)
returns uuid
language sql stable security definer set search_path = ''
as $$
  with ranks(status, rank) as (
    values ('new', 1), ('contacted', 2), ('estimate_scheduled', 3), ('estimated', 4), ('proposal_sent', 5), ('lost', 6),
      ('scheduled', 1), ('active', 2), ('completed', 3))
  select s.id
  from public.pipeline_stages s
  join ranks theirs on theirs.status = s.record_status
  left join ranks mine on mine.status = $3
  where s.org_id = company and s.pipeline = requested_pipeline
    and (s.record_status = $3
      or ($3 not in ('lost', 'completed') and s.record_status not in ('lost', 'completed') and mine.rank is not null))
  order by s.record_status = $3 desc,
    abs(theirs.rank - coalesce(mine.rank, theirs.rank)),
    theirs.rank < coalesce(mine.rank, 0) desc,
    lower(s.name) = lower(btrim(coalesce(raw_stage, ''))) desc,
    case when prefer_last then -s.position else s.position end
  limit 1
$$;
revoke all on function private.derived_pipeline_stage(uuid, text, text, text, boolean) from public, anon, authenticated;

create or replace function public.save_pipeline_stage(
  requested_id uuid, requested_pipeline text, requested_name text, requested_record_status text,
  requested_is_closed boolean)
returns uuid
language plpgsql security definer set search_path = ''
as $$
declare
  existing public.pipeline_stages%rowtype;
  company uuid;
begin
  select * into existing from public.pipeline_stages where id = requested_id for update;
  company := coalesce(existing.org_id, private.home_org_id());
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can edit the pipeline.' using errcode = '42501';
  end if;
  if existing.id is null then
    insert into public.pipeline_stages (id, org_id, pipeline, name, position, record_status, is_closed)
    values (requested_id, company, requested_pipeline, btrim(requested_name),
      coalesce((select max(position) from public.pipeline_stages where org_id = company and pipeline = requested_pipeline), 0) + 1,
      requested_record_status, coalesce(requested_is_closed, false));
  else
    if requested_record_status <> existing.record_status then
      if exists (select 1 from public.pipeline_placements where stage_id = existing.id) then
        raise exception 'Move the cards out of "%" before changing what it counts as.', existing.name using errcode = '22023';
      end if;
      if requested_record_status in ('lost', 'completed') and not exists (
          select 1 from public.pipeline_stages where org_id = company and pipeline = existing.pipeline
            and id <> existing.id and record_status not in ('lost', 'completed')) then
        raise exception 'Keep at least one column for open %.',
          case when existing.pipeline = 'jobs' then 'jobs' else 'deals' end using errcode = '22023';
      end if;
    end if;
    update public.pipeline_stages set name = btrim(requested_name), record_status = requested_record_status,
      is_closed = coalesce(requested_is_closed, false), updated_at = now()
    where id = existing.id;
  end if;
  return requested_id;
end
$$;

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
  if not exists (select 1 from public.pipeline_stages where org_id = stage.org_id and pipeline = stage.pipeline
      and id <> stage.id and record_status not in ('lost', 'completed')) then
    raise exception 'Keep at least one column for open %.',
      case when stage.pipeline = 'jobs' then 'jobs' else 'deals' end using errcode = '22023';
  end if;
  delete from public.pipeline_stages where id = stage.id;
end
$$;

notify pgrst, 'reload schema';
commit;
