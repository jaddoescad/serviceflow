# Open-source snapshot cleanup

Completed November 15, 2026. This snapshot was prepared separately from the production checkout. This cleanup made no edits to the production checkout or database records and performed no deployment. Database access was limited to schema catalogs, with the owner's approval; no customer rows or stored credential values were exported.

## Completed checklist

- [x] Export only current tracked source. Exclude Git history, local credentials, signing/publishing material, generated outputs, assistant records and unfinished untracked experiments.
- [x] Remove private job/payroll audits, production QA screenshots/JSON, internal delivery/design notes, business metric inserts and the downstream-only accounting migration.
- [x] Replace customer/employee names, addresses and production IDs in retained tests with synthetic fixtures. Remove private customer-specific assertions and job exceptions.
- [x] Remove the personal test-phone reset UI/action, database reset function and texting-hour exception.
- [x] Remove Hermes endpoints/report routines, private company synchronization, hardcoded owner promotion, legacy default-company behavior and cross-project media authorization.
- [x] Require each installation's backend, media origin, sender, support contact, native app identity and optional telemetry settings. Unconfigured application routes fail closed; public legal pages remain readable.
- [x] Remove production-linked live QA/import scripts and private DripJobs import rules. Preserve supported generic, company-configured messaging and lead-intake paths.
- [x] Add durable ignores and safe `.example` configuration files. No credentials, node_modules or build artifacts are part of the release.
- [x] Replace the incomplete migration chain with a sanitized current-schema baseline. Include table constraints, indexes, RLS policies, application permissions, storage-bucket configuration and onboarding behavior. Isolated algorithm fixtures live under `supabase/tests/fixtures`, outside installation migrations.
- [x] Apply the owner's chosen **AGPL-3.0-only** license. Add NOTICE and npm dependency-license metadata. Preserve embedded upstream licenses; reserve trademark rights. Existing project branding is retained.
- [x] Replace private deployment/contributor instructions with independent setup instructions, optional scheduling configuration and local-only test tooling.
- [x] Re-scan the release files and verify web, native, Worker and database behavior as described below.

## Changes needed to preserve behavior after separation

Employee creation now verifies the caller's company membership and explicitly creates the new employee's membership and company pay-rate row. It no longer relies on a trigger assigning every employee to the original company. Time-entry administration now checks membership in the entry's company, scopes mutations to that company, and rejects the former shared admin-token path.

Database tests reproduced an existing conversation-merge failure when a new customer's previous conversation had a workflow card. The baseline moves that card with its conversation history. If both conversations already have cards, it preserves the older reference instead of deleting/orphaning its history.

Obsolete test assumptions were updated to the current API (workflow cards for inbound messages, private messaging credentials, current thumbnail helper and current project queries). Removed imports retain no test-only executable importer.

## Verification

| Check | Result |
| --- | --- |
| Next.js production build | Passed, with no production credentials |
| Web Node tests | 150 passed, 0 failed |
| Declared TypeScript compilation/test scripts | Passed |
| Media Worker | 51 passed, including rejection of a foreign authorization backend |
| Email relay | 6 passed |
| Edge authorization and employee creation | 9 passed |
| Deno email/push tests | 14 tests and 8 steps passed |
| Changed Edge Function type checks | Passed |
| Swift core | 146 passed |
| iOS simulator app build | Passed, signing disabled |
| Android core | 26 passed |
| Android app Kotlin compilation | Passed, no production credentials |
| Fresh PostgreSQL baseline and SQL suite | 12 checks passed; all synthetic rows rolled back |
| Browser | Legal pages render; AGPL rights are stated; missing-backend sign-in fails closed |
| Source privacy search | No matches for audited customer names or former deployment identities in release source |
| Gitleaks directory scan | Two reviewed synthetic-test matches; no confirmed live secret |

The two scanner matches are the synthetic signing value in `supabase/functions/inbound-email/email_test.ts` and PEM formatting around a newly generated ephemeral key in `supabase/functions/_shared/push_test.ts`. Neither contains an installation credential. No scanner allowlist was used to conceal them.

## Verification limits and deployment responsibilities

The baseline was installed into an empty local PostgreSQL 15 database using explicit test interfaces for Supabase-managed Auth, Storage and Realtime. A complete Docker-based Supabase stack, real provider delivery, paid services and device distribution were not exercised. The SQL checks verify schema loading, onboarding, tenant isolation, media/document operations and messaging behavior; the interface fixtures do not certify real Realtime or Storage HTTP transport.

The npm inventory covers 412 lockfile entries. Native transitive-license compliance, third-party contribution ownership and trademark rights cannot be established by a code scan alone. The AGPL applies to the project's original code; dependencies keep their own licenses. Review their notices when distributing binaries.

Before operating a deployment, provide your own service credentials and source-code URL, review the legal templates for your operation, configure integrations deliberately, and verify the full flow on your own test instance. No public repository was created and nothing was published or deployed during cleanup. The snapshot was frozen when cleanup began; later changes in the original checkout are not automatically included.
