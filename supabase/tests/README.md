# Database checks

Run these only on a disposable local test database. The runner loads synthetic fixtures inside a transaction for each SQL test and rolls them back. It refuses remote hosts. Never point these tests at a production database.

`fixtures/` contains isolated SQL versions used by the web unit tests, not installation migrations. Fresh-install and authorization checks use the current baseline in `supabase/migrations/`.

The PostgreSQL platform fixture substitutes Supabase-managed Auth, Storage and Realtime interfaces for offline schema/SQL testing. It does not test HTTP auth, actual Storage bytes, Realtime delivery or outbound network providers. Use a local Supabase stack for those integration checks.

## Run on a plain local PostgreSQL server

Create a fresh disposable database, then run:

```sh
SERVICEFLOW_TEST_DATABASE_URL=postgresql://localhost/serviceflow_test python3 supabase/tests/run.py --plain-postgres
```

The runner installs the offline platform fixture and the real baseline, refuses a nonempty database, and runs each check with rollback. Set `PSQL` if `psql` is not on your PATH. The fixture's network function deliberately raises instead of sending.

For a local Supabase stack whose baseline is already installed and which has no user/business records, omit `--plain-postgres` and use its loopback database URL. Real Supabase Realtime/Storage integration must be checked in that stack, not inferred from the offline fixture.
