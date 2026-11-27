-- Company SOPs: rich text standard operating procedures managed from the SOPs
-- tab. Active company members can read SOPs; managers and admins can create,
-- edit, rename, and delete them.
begin;

create table public.sops (
  id uuid primary key default gen_random_uuid(),
  org_id uuid not null references public.organizations(id) on delete cascade,
  name text not null check (char_length(btrim(name)) between 1 and 200),
  body_html text not null default '' check (char_length(body_html) <= 1000000),
  created_by uuid default auth.uid() references public.employees(id) on delete set null,
  updated_by uuid default auth.uid() references public.employees(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index sops_org_updated_idx
  on public.sops (org_id, updated_at desc);

create function private.sop_guard()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    new.org_id := coalesce(new.org_id, private.web_org_id());
    new.created_by := coalesce(new.created_by, auth.uid());
    new.updated_by := coalesce(new.updated_by, auth.uid());
  else
    if new.org_id <> old.org_id then
      raise exception 'SOPs stay with their company.' using errcode = '42501';
    end if;
    new.updated_at := now();
    new.updated_by := coalesce(auth.uid(), new.updated_by);
  end if;
  return new;
end
$$;
revoke all on function private.sop_guard() from public, anon, authenticated;

create trigger sop_guard before insert or update on public.sops
  for each row execute function private.sop_guard();

alter table public.sops enable row level security;
revoke all on public.sops from anon, authenticated;
grant select, insert, update, delete on public.sops to authenticated;

create policy org_member_read on public.sops for select to authenticated
  using (org_id in (select private.my_org_ids()));
create policy org_manager_insert on public.sops for insert to authenticated
  with check (org_id in (select private.my_managed_org_ids()));
create policy org_manager_update on public.sops for update to authenticated
  using (org_id in (select private.my_managed_org_ids()))
  with check (org_id in (select private.my_managed_org_ids()));
create policy org_manager_delete on public.sops for delete to authenticated
  using (org_id in (select private.my_managed_org_ids()));

select pg_notify('pgrst', 'reload schema');

commit;
