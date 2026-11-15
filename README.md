# ServiceFlow

An open-source admin website and native crew apps for service businesses: customers, proposals, jobs, photos, time tracking and company-scoped messaging.

Licensed under **GNU AGPL version 3 only**. See [LICENSE](LICENSE) and [NOTICE](NOTICE). If you distribute a derivative or run a modified version for network users, provide the corresponding source as required by the license. Third-party dependencies retain their own licenses; see [dependency metadata](docs/dependency-licenses.json).

## Layout

| Directory | Purpose |
| --- | --- |
| `web/` | Next.js admin website |
| `ios/` | SwiftUI crew app and shared Swift core |
| `android/` | Kotlin/Compose crew app and matching Kotlin core |
| `supabase/` | Fresh-install database baseline, Edge Functions and SQL tests |
| `cloudflare/` | Authenticated media Worker and email relay |
| `docs/` | Installation, license inventory and release checklist |

This is a standalone source snapshot. It includes no hosted account, private company data, credentials or Git history. Configure your own services. Private business imports and cross-company backend synchronization are not included.

## Local installation

1. Install Node.js 22+, npm, the Supabase CLI and a Docker-compatible runtime. Native app tooling is described in each app's README.
2. From this directory, run `supabase start`, then `supabase db reset --local` to apply the baseline to the disposable local stack. **The baseline is for a new database only. Do not apply it to an existing production installation.**
3. Copy `web/.env.example` to `web/.env.local`. Set the local Supabase API URL and public anon/publishable key printed by `supabase status`. Never put a service-role key in a `NEXT_PUBLIC_` variable.
4. From `web/`, run `npm ci`, then `npm run dev`. Open `http://localhost:3100`, register an account and create your company. Company creation assigns its creator as owner; it does not grant platform-administrator privileges.
5. Media, email, texts, calendars, push and AI integrations are optional. Configure the services you use as described in [installation](docs/installation.md). Blank media settings fail closed; no fallback points to a shared hosted backend. Sentry is disabled unless you provide your own DSN.

The database contains only schema and generic configuration rows (storage buckets and app compatibility settings). Test customers and employees are created by the test runner and rolled back, not installed as real accounts.

## Checks

- Web: `npm run build` and the `test:*` scripts in `web/package.json`.
- Media Worker: `node --test test/worker.test.js` from `cloudflare/project-media-worker/`.
- Email relay: `node --test test/worker.test.mjs` from `cloudflare/email-worker/`.
- Swift core: `swift run ServiceFlowCoreChecks` from `ios/ServiceFlowKit/`.
- Android: `./gradlew :core:test :app:compileDebugKotlin` from `android/`, with `ANDROID_HOME` set.
- Database: see [database checks](supabase/tests/README.md). Test only on a disposable local database with synthetic records.

See [cleanup and verification](docs/open-source-cleanup.md) for what was changed and the limits of the release checks. Before publishing a fork, set your own support address, bundle IDs and legal policy. Link to the corresponding source of your deployed version using `NEXT_PUBLIC_SOURCE_CODE_URL`.
