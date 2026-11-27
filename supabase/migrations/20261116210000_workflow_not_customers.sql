-- Appointment workflows: numbers that aren't customers (crew, subcontractors,
-- suppliers). A card closed as "Not a customer", by a manager or on the AI's
-- say-so, remembers the number, and texts and calls with it never make or
-- reopen a card again, the same as a staff member's phone. Settings lists the
-- numbers so one can be removed.

create table if not exists private.workflow_not_customers (
  org_id uuid not null references public.organizations (id) on delete cascade,
  -- The last 10 digits, as the team-number check compares them.
  phone_key text not null check (phone_key ~ '^\d{10}$'),
  name text,
  reason text,
  created_by uuid references public.employees (id) on delete set null,
  created_at timestamptz not null default now(),
  primary key (org_id, phone_key)
);

alter table private.workflow_not_customers enable row level security;

-- Staff phones, and numbers marked not a customer.
create or replace function private.workflow_is_team_number(company uuid, handle text)
 returns boolean
 language sql
 stable security definer
 set search_path to ''
as $function$
  select char_length(regexp_replace(coalesce(handle, ''), '\D', '', 'g')) >= 10
    and (exists (
      select 1 from public.org_members m
      join public.employees e on e.id = m.user_id
      where m.org_id = company
        and char_length(regexp_replace(coalesce(e.phone, ''), '\D', '', 'g')) >= 10
        and right(regexp_replace(e.phone, '\D', '', 'g'), 10) = right(regexp_replace(handle, '\D', '', 'g'), 10))
    or exists (
      select 1 from private.workflow_not_customers n
      where n.org_id = company and n.phone_key = right(regexp_replace(handle, '\D', '', 'g'), 10)))
$function$;

-- Close a card as not a customer and remember its number.
create or replace function public.workflow_not_customer(requested_card uuid, requested_reason text default null)
 returns jsonb
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
  card public.workflow_cards%rowtype;
  person public.contacts%rowtype;
  handle text;
  key text;
  why text := left(nullif(btrim(requested_reason), ''), 300);
begin
  select * into card from public.workflow_cards where id = requested_card and org_id = company;
  if not found then
    raise exception 'That card is gone.' using errcode = 'P0002';
  end if;
  select c.* into person from public.contacts c
  where c.id = coalesce((select l.contact_id from public.leads l where l.id = card.lead_id),
    (select cv.contact_id from public.conversations cv where cv.id = card.conversation_id));
  handle := coalesce(person.phone, (select cv.handle from public.conversations cv where cv.id = card.conversation_id));
  if char_length(regexp_replace(coalesce(handle, ''), '\D', '', 'g')) < 10 then
    raise exception 'This card has no phone number to remember.' using errcode = '22023';
  end if;
  key := right(regexp_replace(handle, '\D', '', 'g'), 10);
  insert into private.workflow_not_customers (org_id, phone_key, name, reason, created_by)
  values (company, key, nullif(btrim(person.name), ''), why, auth.uid())
  on conflict (org_id, phone_key) do update set name = coalesce(excluded.name, private.workflow_not_customers.name),
    reason = coalesce(excluded.reason, private.workflow_not_customers.reason);
  -- Every open card for this number.
  update public.workflow_cards w set stage = 'closed', reason = left('Not a customer' || coalesce(': ' || why, ''), 500),
    suggestion = null, suggested_at = null, follow_up_at = null, updated_at = now()
  where w.org_id = company and w.stage <> 'closed'
    and (w.id = card.id
      or (w.conversation_id in (select cv.id from public.conversations cv
        where cv.org_id = company and right(regexp_replace(coalesce(cv.handle, ''), '\D', '', 'g'), 10) = key)));
  perform private.workflow_log(card.id, company, 'closed', left('Not a customer' || coalesce(': ' || why, ''), 500));
  return jsonb_build_object('phone', handle);
end
$function$;

revoke all on function public.workflow_not_customer(uuid, text) from public, anon;
grant execute on function public.workflow_not_customer(uuid, text) to authenticated;

create or replace function public.workflow_not_customers()
 returns jsonb
 language sql
 stable security definer
 set search_path to ''
as $function$
  select coalesce(jsonb_agg(jsonb_build_object('phone', n.phone_key, 'name', n.name, 'reason', n.reason, 'at', n.created_at)
    order by n.created_at desc), '[]'::jsonb)
  from private.workflow_not_customers n where n.org_id = public.booking_staff_org()
$function$;

revoke all on function public.workflow_not_customers() from public, anon;
grant execute on function public.workflow_not_customers() to authenticated;

create or replace function public.workflow_remove_not_customer(requested_phone text)
 returns void
 language plpgsql
 security definer
 set search_path to ''
as $function$
begin
  delete from private.workflow_not_customers
  where org_id = public.booking_staff_org() and phone_key = right(regexp_replace(coalesce(requested_phone, ''), '\D', '', 'g'), 10);
end
$function$;

revoke all on function public.workflow_remove_not_customer(text) from public, anon;
grant execute on function public.workflow_remove_not_customer(text) to authenticated;
