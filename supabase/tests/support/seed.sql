-- Synthetic records for a disposable LOCAL database, inside the test transaction.
insert into auth.users(id,email,raw_user_meta_data) values
 ('10000000-0000-4000-8000-000000000001','owner@example.invalid','{"full_name":"Example Owner"}'),
 ('10000000-0000-4000-8000-000000000002','crew@example.invalid','{"full_name":"Example Crew"}'),
 ('10000000-0000-4000-8000-000000000003','outsider@example.invalid','{"full_name":"Other Owner"}');
insert into public.employees(id,email,full_name,role,is_active) select id,email,raw_user_meta_data->>'full_name',case when id='10000000-0000-4000-8000-000000000002' then 'painter' else 'admin' end,true from auth.users;
insert into public.organizations(id,name,slug,created_by) values
 ('10000000-0000-4000-8000-000000000010','Example Company','example-company','10000000-0000-4000-8000-000000000001'),
 ('10000000-0000-4000-8000-000000000020','Other Company','other-company','10000000-0000-4000-8000-000000000003');
insert into public.org_members(org_id,user_id,role,is_active) values
 ('10000000-0000-4000-8000-000000000010','10000000-0000-4000-8000-000000000001','owner',true),
 ('10000000-0000-4000-8000-000000000010','10000000-0000-4000-8000-000000000002','crew',true),
 ('10000000-0000-4000-8000-000000000020','10000000-0000-4000-8000-000000000003','owner',true);
select set_config('serviceflow.org_id','10000000-0000-4000-8000-000000000010',true);
select set_config('request.jwt.claims','{"sub":"10000000-0000-4000-8000-000000000001","role":"authenticated"}',true);
insert into public.contacts(id,name,kind,org_id) values ('10000000-0000-4000-8000-000000000030','Example Customer','customer','10000000-0000-4000-8000-000000000010');
insert into public.leads(id,contact_id,status,source,org_id,created_at,captured_at) values
 ('10000000-0000-4000-8000-000000000040','10000000-0000-4000-8000-000000000030','new','Test','10000000-0000-4000-8000-000000000010',now(),now()),
 ('10000000-0000-4000-8000-000000000041','10000000-0000-4000-8000-000000000030','new','Test','10000000-0000-4000-8000-000000000010',now(),now());
insert into public.jobs(id,name,status,started_on,org_id,contact_id,lead_id,source) values
 ('10000000-0000-4000-8000-000000000050','Example Project','scheduled','2026-11-15','10000000-0000-4000-8000-000000000010','10000000-0000-4000-8000-000000000030','10000000-0000-4000-8000-000000000040','Test');
insert into public.project_documents(id,project_id,name,kind,body_html,created_by,updated_at) values
 ('10000000-0000-4000-8000-000000000060','10000000-0000-4000-8000-000000000050','Example page','page','<p>Example</p>','10000000-0000-4000-8000-000000000001',now()-interval '1 hour');
