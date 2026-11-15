#!/usr/bin/env python3
"""Run baseline SQL checks only against an empty disposable LOCAL database."""
import argparse
import os
from pathlib import Path
import subprocess
from urllib.parse import urlsplit, unquote

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--plain-postgres', action='store_true', help='Install offline Supabase interface fixtures in a fresh plain PostgreSQL database')
args = parser.parse_args()
url = os.environ.get('SERVICEFLOW_TEST_DATABASE_URL', '')
parsed = urlsplit(url)
if parsed.scheme not in ('postgres', 'postgresql') or parsed.hostname not in ('localhost', '127.0.0.1', '::1'):
    raise SystemExit('Set SERVICEFLOW_TEST_DATABASE_URL to a disposable loopback PostgreSQL database.')
if parsed.query or parsed.fragment:
    raise SystemExit('Connection query/fragment overrides are not permitted.')
# Keep the connection string out of process arguments and output.
env = {k:v for k,v in os.environ.items() if not k.startswith('PG')}
env['PGHOST'] = parsed.hostname
env['PGPORT'] = str(parsed.port or 5432)
env['PGDATABASE'] = unquote(parsed.path.lstrip('/'))
if parsed.username: env['PGUSER'] = unquote(parsed.username)
if parsed.password: env['PGPASSWORD'] = unquote(parsed.password)
env['PGCONNECT_TIMEOUT'] = '5'
psql = os.environ.get('PSQL', 'psql')
root = Path(__file__).resolve().parent

def run(sql):
    return subprocess.run([psql, '-X', '-q', '-A', '-t', '-v', 'ON_ERROR_STOP=1'], input=sql, text=True, capture_output=True, env=env)

def require(sql):
    result = run(sql)
    if result.returncode:
        raise SystemExit(result.stderr)
    return result.stdout.strip()

if args.plain_postgres:
    empty = require("SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname IN ('public','private','auth','storage') AND c.relkind IN ('r','v');")
    if empty != '0':
        raise SystemExit('Plain-PostgreSQL bootstrap requires an empty database.')
    require((root/'support/platform-fixture.sql').read_text())
    for migration in sorted((root.parent/'migrations').glob('*.sql')):
        require(migration.read_text())
# Refuse to test a local database containing user accounts or customer records.
require("DO $$BEGIN IF EXISTS(SELECT 1 FROM auth.users) OR EXISTS(SELECT 1 FROM public.organizations) OR EXISTS(SELECT 1 FROM public.contacts) OR EXISTS(SELECT 1 FROM public.jobs) THEN RAISE EXCEPTION 'Test database must contain no accounts or business records'; END IF; END$$;")
seed = (root/'support/seed.sql').read_text()
failed = []
for path in sorted(root.glob('*.sql')):
    result = run('BEGIN;\n'+seed+'\n'+path.read_text()+'\nROLLBACK;')
    print(('PASS ' if result.returncode == 0 else 'FAIL ')+path.name)
    if result.returncode:
        print(result.stderr)
        failed.append(path.name)
if failed:
    raise SystemExit(1)
print('All SQL checks passed; synthetic rows were rolled back.')
