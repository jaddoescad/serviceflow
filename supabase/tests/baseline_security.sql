-- Fresh-baseline and company-isolation checks, with only synthetic seed records.
do $$
declare company_count integer; denied boolean := false;
begin
  if exists (select 1 from pg_proc where proname like 'hermes_%' or proname in
      ('legacy_default_org_id','workflow_debug_reset','is_test_phone','claim_serviceflow_sync')) then
    raise exception 'Private company behavior survived the baseline';
  end if;
  if exists (select 1 from pg_class c join pg_namespace n on n.oid=c.relnamespace
      where n.nspname in ('public','private') and c.relkind='r' and not c.relrowsecurity) then
    raise exception 'Table without RLS';
  end if;
  if exists (select 1 from public.platform_admins) then raise exception 'Implicit platform administrator'; end if;
  perform set_config('role','authenticated',true);
  select count(*) into company_count from public.organizations;
  if company_count<>1 then raise exception 'Company isolation failed'; end if;
  begin
    update public.contacts set org_id='10000000-0000-4000-8000-000000000020'
    where id='10000000-0000-4000-8000-000000000030';
  exception when insufficient_privilege then denied:=true; end;
  if not denied then raise exception 'Cross-company reassignment was allowed'; end if;
  denied:=false;
  begin
    perform private.set_acting_org('10000000-0000-4000-8000-000000000020');
  exception when insufficient_privilege then denied:=true; end;
  if not denied then raise exception 'Company context bypass'; end if;
  perform set_config('role','anon',true);
  denied:=false;
  begin perform * from private.org_messaging;
  exception when insufficient_privilege then denied:=true; end;
  if not denied then raise exception 'Anonymous private-key access'; end if;
end$$;
reset role;
select set_config('serviceflow.org_id','',true);
select set_config('request.jwt.claims','',true);
insert into auth.users(id,email,raw_user_meta_data)
values('10000000-0000-4000-8000-000000000004','new-owner@example.invalid','{"full_name":"New Owner"}');
select set_config('request.jwt.claims','{"sub":"10000000-0000-4000-8000-000000000004","role":"authenticated"}',true);
set local role authenticated;
do $$
declare result jsonb;
begin
  result:=public.create_company('New Example Company','painting');
  if result->>'role'<>'owner' then raise exception 'Onboarding did not create an owner'; end if;
  if (select count(*) from public.organizations)<>1 then raise exception 'New owner sees another company'; end if;
end$$;
reset role;
