-- Keep workflow_cards linked when merging a stray (contact_id IS NULL)
-- conversation into a contact's conversation. Previously, deleting the stray
-- conversation triggered ON DELETE SET NULL on workflow_cards.conversation_id,
-- leaving orphaned Maybe lead cards with no messages or customer history.

create or replace function private.conversation_for(company uuid, requested_contact uuid, requested_handle text)
returns uuid
language plpgsql security definer set search_path = ''
as $$
declare
  conversation uuid;
  stray public.conversations%rowtype;
  stray_card public.workflow_cards%rowtype;
  has_conv_card boolean;
  has_contact_card boolean;
begin
  if requested_contact is null then
    insert into public.conversations (org_id, handle) values (company, requested_handle)
    on conflict (org_id, handle) where contact_id is null do nothing;
    select id into conversation from public.conversations
    where org_id = company and contact_id is null and handle = requested_handle;
    return conversation;
  end if;

  insert into public.conversations (org_id, contact_id) values (company, requested_contact)
  on conflict (org_id, contact_id) where contact_id is not null do nothing;
  select id into conversation from public.conversations
  where org_id = company and contact_id = requested_contact;

  if requested_handle is not null then
    select * into stray from public.conversations
    where org_id = company and contact_id is null and handle = requested_handle
    for update;
    if found then
      update public.conversation_messages set conversation_id = conversation where conversation_id = stray.id;
      update public.outbound_messages set conversation_id = conversation where conversation_id = stray.id;
      update public.conversations c set
        is_unread = c.is_unread or stray.is_unread,
        last_message_at = greatest(c.last_message_at, stray.last_message_at),
        last_message_preview = case when stray.last_message_at > coalesce(c.last_message_at, '-infinity')
          then stray.last_message_preview else c.last_message_preview end,
        last_message_channel = case when stray.last_message_at > coalesce(c.last_message_at, '-infinity')
          then stray.last_message_channel else c.last_message_channel end,
        last_message_direction = case when stray.last_message_at > coalesce(c.last_message_at, '-infinity')
          then stray.last_message_direction else c.last_message_direction end
      where c.id = conversation;

      -- Preserve or close any workflow card pointing at the stray conversation before deleting it.
      select * into stray_card from public.workflow_cards
      where conversation_id = stray.id
      for update;
      if found then
        select exists (
          select 1 from public.workflow_cards wc
          where wc.conversation_id = conversation and wc.id <> stray_card.id
        ) into has_conv_card;

        select exists (
          select 1 from public.workflow_cards wc
          join public.leads l on l.id = wc.lead_id
          where wc.id <> stray_card.id
            and l.contact_id = requested_contact
            and wc.stage <> 'closed'
        ) into has_contact_card;

        if stray_card.lead_id is null and (has_conv_card or has_contact_card) then
          update public.workflow_cards set
            stage = 'closed',
            reason = coalesce(reason, 'dealt_with'),
            closed_at = coalesce(closed_at, now()),
            suggestion = null,
            suggested_at = null,
            read_step = null,
            follow_up_at = null,
            conversation_id = null,
            updated_at = now()
          where id = stray_card.id and stage not in ('booked', 'closed');
        elsif not has_conv_card then
          update public.workflow_cards set
            conversation_id = conversation,
            updated_at = now()
          where id = stray_card.id;
        end if;
      end if;

      delete from public.conversations where id = stray.id;
    end if;
  end if;
  return conversation;
end
$$;

revoke all on function private.conversation_for(uuid, uuid, text) from public, anon, authenticated;

-- Close any currently open orphaned cards (no conversation_id and no lead_id)
-- left behind by earlier stray conversation merges.
update public.workflow_cards set
  stage = 'closed',
  reason = coalesce(reason, 'dealt_with'),
  closed_at = coalesce(closed_at, now()),
  suggestion = null,
  suggested_at = null,
  read_step = null,
  follow_up_at = null,
  updated_at = now()
where conversation_id is null
  and lead_id is null
  and stage not in ('booked', 'closed');
