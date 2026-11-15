# Contributor notes

Work on the current branch unless asked otherwise. Keep changes scoped and preserve tenant authorization and data integrity. Never use real customer or employee records for tests.

- `web/`: Next.js admin; run npm commands here.
- `ios/ServiceFlowKit`: Swift core; run `swift run ServiceFlowCoreChecks` after core changes.
- `android/core`: matching Android core; run `./gradlew :core:test` from `android/` after core changes. Keep the native core behavior aligned.
- `supabase/`: shared database and Edge Functions. Use a disposable local database for tests.
- `cloudflare/`: authenticated media and email Workers; each Worker owns its tests and configuration.

Keep credentials, signing files, production records and generated build output outside source control. Configure your own deployment; no shared hosted project is supplied. Do not deploy or send customer messages during tests. Verify changed UI in a browser and test authorization across companies.
