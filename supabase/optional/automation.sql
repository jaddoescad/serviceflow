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


select cron.schedule('workflow-follow-ups', '*/10 * * * *', 'select private.workflow_follow_ups_due()');
