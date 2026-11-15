# Independent installation

Use a new Supabase project or local Supabase stack. The baseline assumes Supabase-managed Auth (`auth.users`, `auth.uid()`), Storage and Realtime schemas and the `pgcrypto`/`uuid-ossp` extensions. Vault and `pg_net` are needed for message dispatch; cron is needed for scheduled work. No production data or credentials should be copied to initialize an installation.

## Web and native apps

Set the web variables in `web/.env.example`. `NEXT_PUBLIC_SUPABASE_ANON_KEY` accepts the installation's public anon or publishable key. Set both `PROJECT_MEDIA_API_URL` and `NEXT_PUBLIC_PROJECT_MEDIA_API_URL` to your media Worker. Set `NEXT_PUBLIC_SUPPORT_EMAIL` to your support address. Configure `NEXT_PUBLIC_SOURCE_CODE_URL` with the source corresponding to the version you operate. Review the included hosted-service terms/privacy templates for your own operation; those terms do not override AGPL reuse rights.

For iOS, copy `Config/Local.xcconfig.example` to ignored `Config/Local.xcconfig`, set a unique bundle ID and supply your own signing team. For Android, copy `local.properties.example` to ignored `local.properties` and fill the SDK path, public backend values, unique application ID and optional Maps key. Never copy another installation's signing keys or publisher JSON.

Telemetry is opt-in: set `NEXT_PUBLIC_SENTRY_DSN` for web, `SENTRY_DSN` in iOS local configuration or Android local properties. Source-map/debug-symbol upload additionally requires your own `SENTRY_AUTH_TOKEN`, `SENTRY_ORG` and `SENTRY_PROJECT`. Keep the auth token private. Public DSNs are ingestion addresses, not admin credentials.

## Media

Install the pinned dependencies in `cloudflare/project-media-worker`, create your own private R2 bucket, and update its `wrangler.jsonc` bucket name. Configure `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` for your installation. The Worker validates every object's access through the caller's Supabase token and RLS. It does not accept a separate company's database as an authorization source.

The `document-assets` Supabase bucket is intentionally public for customer-facing proposal files, under randomized object names. Use it only for assets intended to be shared with recipients. `project-documents` and `message-attachments` remain private, with company policies. Media in R2 remains private.

## Optional outbound services

Edge Functions read secrets from their deployment environment. The function settings disable gateway JWT parsing because these handlers validate session tokens, company capabilities or cron/webhook secrets in their own code. Keep those checks in place. Supabase supplies its own URL and service-role key; never ship those server credentials to a client. The files under `supabase/functions` list the precise variables each integration requires.

- Messages and calendar: set `APP_URL` to your website origin and `MESSAGES_CRON_SECRET` to a unique random secret. Configure Vault names `project_url` (your Supabase origin) and `messages_cron_secret` (the matching secret). Set the database setting `app.settings.site_url` to your website origin for database-rendered links. Supply these values through your deployment's secret management, not committed SQL.
- Email: configure your verified sender and relay as described in `cloudflare/email-worker/README.md`. Inbound replies require `INBOUND_EMAIL_DOMAIN` and `INBOUND_EMAIL_TOKEN` and an inbound provider calling `inbound-email`.
- Texts: each company connects its own Quo account in Settings. Company keys stay server-side.
- Calendar: configure `GOOGLE_CLIENT_ID` and `GOOGLE_CLIENT_SECRET` in the web and calendar function environments, and register your own OAuth callback origin.
- Push: configure your own APNs key, key ID, team ID and app topic. Reminder functions require their own cron secrets.
- AI: configure each company's agent settings. Do not reuse an installation's provider keys.

After configuring and deploying the corresponding functions, apply the optional schedules in `supabase/optional/automation.sql` to your own project. Do not enable outbound schedules until you intend that installation to send messages. A local SQL test fixture deliberately disables outbound network calls.

## Production

Deploy the web app from `web/` to your chosen host. Set your own environment variables and public origin. Use a separate test installation first. Configure Auth redirect URLs and email delivery for that origin; deploy the Edge Functions you use, enable optional services and verify signup, company isolation and media access with synthetic users.

The source snapshot includes no credentials or link to an existing hosting project. It does not create a platform administrator automatically. If you need one, explicitly assign your own account through an administrative database connection after verifying the account identity.

Keep `.env*`, `Local.xcconfig`, `Signing.xcconfig`, `local.properties`, signing stores and `.release-private/` out of source control. Do not publish dependencies, generated builds, local assistant records or deployment logs as part of a source snapshot.
