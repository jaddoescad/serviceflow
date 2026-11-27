-- Optional schedules for an independently configured installation.
-- Requires pg_cron, pg_net, Vault and the named Edge Functions/secrets.
CREATE EXTENSION IF NOT EXISTS pg_cron;
CREATE EXTENSION IF NOT EXISTS pg_net WITH SCHEMA extensions;

-- Deliver queued drips and customer messages every minute. The bearer token
-- lives in Vault as messages_cron_secret and in the function's
-- MESSAGES_CRON_SECRET; neither is stored in this repository.
select cron.schedule(
  'send-outbound-messages',
  '* * * * *',
  $$
  select net.http_post(
    url := (
      select decrypted_secret
      from vault.decrypted_secrets
      where name = 'project_url'
      limit 1
    ) || '/functions/v1/send-messages',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'Authorization', 'Bearer ' || (
        select decrypted_secret
        from vault.decrypted_secrets
        where name = 'messages_cron_secret'
        limit 1
      )
    ),
    body := '{}'::jsonb
  );
  $$
);

-- Push queued appointment and job changes to connected Google Calendars every
-- minute. Uses the same Vault bearer secret as send-messages.
select cron.schedule(
  'calendar-sync',
  '* * * * *',
  $$
  select net.http_post(
    url := (
      select decrypted_secret
      from vault.decrypted_secrets
      where name = 'project_url'
      limit 1
    ) || '/functions/v1/calendar-sync',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'Authorization', 'Bearer ' || (
        select decrypted_secret
        from vault.decrypted_secrets
        where name = 'messages_cron_secret'
        limit 1
      )
    ),
    body := '{}'::jsonb
  );
  $$
);

-- Keep a configured import running.
select cron.schedule(
  'quo-sync',
  '* * * * *',
  $$
  select net.http_post(
    url := (
      select decrypted_secret
      from vault.decrypted_secrets
      where name = 'project_url'
      limit 1
    ) || '/functions/v1/quo',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'Authorization', 'Bearer ' || (
        select decrypted_secret
        from vault.decrypted_secrets
        where name = 'messages_cron_secret'
        limit 1
      )
    ),
    body := '{}'::jsonb
  )
  where exists (select 1 from private.org_messaging where quo_sync_status = 'running');
  $$
);


-- Ask the web app to draft due workflow cards every minute (also sweeps due
-- follow-ups and calendar bookings via workflow_enqueue_due_timers()).
-- Requires Vault secrets `app_url` (your website origin) and `workflow_draft_secret`
-- (matching the web app's WORKFLOW_CRON_SECRET).
select cron.schedule(
  'workflow-drafts',
  '* * * * *',
  $$
  select net.http_post(
    url := (
      select decrypted_secret
      from vault.decrypted_secrets
      where name = 'app_url'
      limit 1
    ) || '/api/workflows/draft',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'Authorization', 'Bearer ' || (
        select decrypted_secret
        from vault.decrypted_secrets
        where name = 'workflow_draft_secret'
        limit 1
      )
    ),
    body := '{}'::jsonb,
    timeout_milliseconds := 120000
  );
  $$
);

-- Prune detailed workflow prompt/input snapshots older than 90 days.
select cron.schedule(
  'workflow-trail-detail',
  '17 4 * * *',
  $$update public.workflow_trail set detail = null where detail is not null and at < now() - interval '90 days'$$
);

-- Poll connected Gmail accounts every minute using the same Vault bearer secret as send-messages.
select cron.schedule(
  'gmail-sync',
  '* * * * *',
  $$
  select net.http_post(
    url := (
      select decrypted_secret
      from vault.decrypted_secrets
      where name = 'project_url'
      limit 1
    ) || '/functions/v1/gmail-sync',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'Authorization', 'Bearer ' || (
        select decrypted_secret
        from vault.decrypted_secrets
        where name = 'messages_cron_secret'
        limit 1
      )
    ),
    body := '{}'::jsonb,
    timeout_milliseconds := 55000
  );
  $$
);
