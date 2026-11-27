-- 1. Inline editing of customer name, address and email from a workflow card.
-- 2. Undo actions for "No reply needed" and "Remove hold".
-- 3. Hold hygiene: exclude dayOnly entries from active holds in workflow_card.

alter table public.workflow_cards
  add column if not exists address_draft text;

create or replace function public.workflow_update_contact(
  requested_card uuid,
  requested_name text default null,
  requested_address text default null,
  requested_email text default null
)
 returns jsonb
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
  card public.workflow_cards%rowtype;
  deal public.leads%rowtype;
  person uuid;
  clean_name text;
  clean_email text;
  clean_address text;
begin
  select * into card from public.workflow_cards where id = requested_card and org_id = company for update;
  if not found then
    raise exception 'That card is gone.' using errcode = 'P0002';
  end if;
  select * into deal from public.leads where id = card.lead_id;
  person := coalesce(deal.contact_id, (select cv.contact_id from public.conversations cv where cv.id = card.conversation_id));

  perform set_config('serviceflow.org_id', company::text, true);

  if requested_name is not null then
    clean_name := left(nullif(btrim(requested_name), ''), 160);
    if clean_name is null then
      raise exception 'Name cannot be blank.' using errcode = '22023';
    end if;
    if person is not null then
      update public.contacts set name = clean_name, updated_at = now()
      where id = person and org_id = company;
    end if;
    if card.conversation_id is not null then
      update public.conversations set name = clean_name, updated_at = now()
      where id = card.conversation_id and org_id = company;
    end if;
  end if;

  if requested_email is not null then
    clean_email := lower(nullif(btrim(requested_email), ''));
    if clean_email is not null and clean_email !~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' then
      raise exception 'Enter a valid email address.' using errcode = '22023';
    end if;
    if person is not null then
      update public.contacts set
        email = clean_email,
        normalized_email = clean_email,
        updated_at = now()
      where id = person and org_id = company;
    end if;
  end if;

  if requested_address is not null then
    clean_address := left(nullif(btrim(requested_address), ''), 300);
    if card.lead_id is not null then
      update public.leads set address = clean_address, updated_at = now()
      where id = card.lead_id and org_id = company;
      update public.workflow_cards set address_draft = null, address_check = null, updated_at = now()
      where id = card.id;
    else
      update public.workflow_cards set address_draft = clean_address, address_check = null, updated_at = now()
      where id = card.id;
    end if;
  end if;

  return jsonb_build_object('cardId', card.id);
end
$function$;
revoke all on function public.workflow_update_contact(uuid, text, text, text) from public, anon;
grant execute on function public.workflow_update_contact(uuid, text, text, text) to authenticated;

create or replace function public.workflow_undismiss_reply(requested_card uuid)
 returns jsonb
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  company uuid := public.booking_staff_org();
  card public.workflow_cards%rowtype;
begin
  select * into card from public.workflow_cards where id = requested_card and org_id = company for update;
  if not found then
    raise exception 'That card is gone.' using errcode = 'P0002';
  end if;
  update public.workflow_cards set dismissed_at = null, updated_at = now() where id = card.id;
  perform private.workflow_log(card.id, company, 'undismissed', 'Undid no reply needed');
  return jsonb_build_object('cardId', card.id);
end
$function$;
revoke all on function public.workflow_undismiss_reply(uuid) from public, anon;
grant execute on function public.workflow_undismiss_reply(uuid) to authenticated;

create or replace function public.workflow_restore_hold(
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
  other record;
begin
  select * into card from public.workflow_cards where id = requested_card and org_id = company;
  if not found then
    raise exception 'That card is gone.' using errcode = 'P0002';
  end if;

  for other in
    select o.id
    from public.workflow_cards o
    where o.org_id = company
      and (include_self or o.id <> card.id)
      and o.stage not in ('booked', 'closed')
      and exists (
        select 1 from jsonb_array_elements(coalesce(o.offered, '[]'::jsonb)) t
        where t ->> 'personId' = requested_person::text
          and (t ? 'releasedAt')
          and t ->> 'releasedFor' = requested_card::text
          and abs(extract(epoch from (t ->> 'startsAt')::timestamptz - requested_starts_at)) < minutes * 60)
    for update of o
  loop
    update public.workflow_cards o set offered = (
        select jsonb_agg(case
            when t ->> 'personId' = requested_person::text
              and (t ? 'releasedAt')
              and t ->> 'releasedFor' = requested_card::text
              and abs(extract(epoch from (t ->> 'startsAt')::timestamptz - requested_starts_at)) < minutes * 60
            then t - 'releasedAt' - 'releasedFor'
            else t end order by n)
        from jsonb_array_elements(o.offered) with ordinality as x(t, n)),
      updated_at = now()
    where o.id = other.id;
  end loop;
  return jsonb_build_object('cardId', card.id);
end
$function$;
revoke all on function public.workflow_restore_hold(uuid, uuid, timestamptz, boolean) from public, anon;
grant execute on function public.workflow_restore_hold(uuid, uuid, timestamptz, boolean) to authenticated;

-- Patch workflow_card: exclude dayOnly holds and fall back to address_draft when no deal exists yet.
do $patch$
declare
  targets text[][] := array[
    array['public.workflow_card(uuid)',
          '''address'', coalesce(nullif(btrim(d.address), ''''), deal.address,',
          '''address'', coalesce(nullif(btrim(d.address), ''''), nullif(btrim(deal.address), ''''), nullif(btrim(card.address_draft), ''''),'],
    array['public.workflow_card(uuid)',
          'and (t ->> ''startsAt'')::timestamptz > now() and not (t ? ''releasedAt'')',
          'and (t ->> ''startsAt'')::timestamptz > now() and not (t ? ''releasedAt'') and not coalesce((t ->> ''dayOnly'')::boolean, false)']];
  i integer;
  body text;
begin
  for i in 1 .. array_length(targets, 1) loop
    body := pg_get_functiondef(targets[i][1]::regprocedure);
    if (char_length(body) - char_length(replace(body, targets[i][2], ''))) / char_length(targets[i][2]) <> 1 then
      raise exception '% changed (piece %)', targets[i][1], i;
    end if;
    execute replace(body, targets[i][2], targets[i][3]);
  end loop;
end
$patch$;
