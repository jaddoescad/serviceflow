-- Plain columns: a column can count as nothing. It holds the cards dragged
-- into it whatever their status, and moving a card there leaves the deal or
-- job as it is (move_pipeline_card already skips a column with no status).
begin;

alter table public.pipeline_stages alter column record_status drop not null;

-- A card stays in the column it was put in when that column counts as its
-- status or as nothing; otherwise its status decides.
create or replace function private.current_pipeline_stage(target_record uuid)
returns uuid
language sql stable security definer set search_path = ''
as $$
  select coalesce(
    (select ps.id from public.pipeline_placements pp
     join public.pipeline_stages ps on ps.id = pp.stage_id
     where pp.record_id = target_record and (ps.record_status = x.status or ps.record_status is null)),
    private.derived_pipeline_stage(x.org_id, x.pipeline, x.status, x.raw_stage, x.prefer_last))
  from (
    select l.org_id, 'sales' as pipeline, l.status, l.pipeline_stage_raw as raw_stage,
      l.status = 'lost' and exists (
        select 1 from public.quotes q where q.lead_id = l.id and q.status <> 'superseded') as prefer_last
    from public.leads l
    where l.id = target_record and l.status not in ('won', 'cancelled')
    union all
    select j.org_id, 'jobs', j.status, null,
      j.status = 'completed' or (j.status = 'scheduled' and j.scheduled_on is not null)
    from public.jobs j
    where j.id = target_record and j.status in ('scheduled', 'active', 'completed')
      and j.archived_at is null and j.is_feed_visible is not false
  ) x
$$;

-- Restoring an archived deal into a plain column, and importing customers into
-- one, keep the deal's status (new for an import) instead of copying none.
do $$
declare
  fn regprocedure;
  def text;
  patched text;
begin
  fn := 'public.set_deal_archived(uuid, boolean)'::regprocedure;
  def := pg_get_functiondef(fn);
  patched := replace(def, 'set status = stage.record_status, updated_at = now() where id = deal.id',
    'set status = coalesce(stage.record_status, status), updated_at = now() where id = deal.id');
  if patched = def then raise exception 'set_deal_archived: pattern not found'; end if;
  execute patched;

  fn := 'public.import_customers(uuid, jsonb, uuid, boolean)'::regprocedure;
  def := pg_get_functiondef(fn);
  patched := replace(def, 'values (new_deal, item.id, company, stage.record_status,',
    'values (new_deal, item.id, company, coalesce(stage.record_status, ''new''),');
  if patched = def then raise exception 'import_customers: pattern not found'; end if;
  execute patched;
end
$$;

create or replace function public.save_pipeline_stage(
  requested_id uuid, requested_pipeline text, requested_name text, requested_record_status text,
  requested_is_closed boolean)
returns uuid
language plpgsql security definer set search_path = ''
as $$
declare
  existing public.pipeline_stages%rowtype;
  company uuid;
  status text := nullif(btrim(requested_record_status), '');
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
      status, coalesce(requested_is_closed, false));
  else
    if status is distinct from existing.record_status then
      if exists (select 1 from public.pipeline_placements where stage_id = existing.id) then
        raise exception 'Move the cards out of "%" before changing what it counts as.', existing.name using errcode = '22023';
      end if;
      if (status is null or status in ('lost', 'completed')) and not exists (
          select 1 from public.pipeline_stages where org_id = company and pipeline = existing.pipeline
            and id <> existing.id and record_status not in ('lost', 'completed')) then
        raise exception 'Keep at least one column for open %.',
          case when existing.pipeline = 'jobs' then 'jobs' else 'deals' end using errcode = '22023';
      end if;
    end if;
    update public.pipeline_stages set name = btrim(requested_name), record_status = status,
      is_closed = coalesce(requested_is_closed, false), updated_at = now()
    where id = existing.id;
  end if;
  return requested_id;
end
$$;

notify pgrst, 'reload schema';
commit;
