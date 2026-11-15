import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';
import ts from '../../../web/node_modules/typescript/lib/typescript.js';

const source = readFileSync(new URL('../../functions/admin-time-entries/index.ts', import.meta.url), 'utf8');
const code = ts.transpileModule(source.slice(source.indexOf('async function updateEntry(')), {
  compilerOptions: { target: ts.ScriptTarget.ES2022 },
}).outputText;
const { authorizeRequest, setApproval, deleteEntry } = new Function(`${code}; return { authorizeRequest, setApproval, deleteEntry };`)();
function fixture(role = 'owner', memberOrg = 'company-a', active = true) {
  const writes = [];
  const client = {
    auth: { getUser: async token => token === 'valid' ? { data: { user: { id: 'user-a' } } } : { data: {}, error: new Error('invalid') } },
    from(table) {
      const filters = {};
      let patch;
      const query = {
        select() { return query; },
        eq(key,value) { filters[key] = value; return query; },
        update(value) { patch=value; return query; },
        async maybeSingle() {
          if (table === 'time_entries') {
            if (patch) writes.push({table,patch,filters});
            return { data: { id: 'entry-a', org_id: 'company-a' } };
          }
          assert.equal(table, 'org_members');
          assert.equal(filters.user_id, 'user-a');
          assert.equal(filters.is_active, true);
          return { data: active && filters.org_id === memberOrg ? { role } : null };
        },
        then(resolve) { writes.push({table,patch,filters}); return Promise.resolve({error:null}).then(resolve); },
      };
      return query;
    },
  };
  return { client,writes };
}
const request = () => new Request('https://example.invalid', { headers: { Authorization: 'Bearer valid' } });
test('company owner is authorized using membership, not global employee role', async () => {
  const f=fixture();
  const actor=await authorizeRequest(request(),f.client,'entry-a');
  assert.deepEqual(actor,{userId:'user-a',orgId:'company-a',role:'admin'});
  await setApproval(f.client,{id:'entry-a'},actor,true);
  await deleteEntry(f.client,{id:'entry-a'},actor);
  assert.equal(f.writes.length,2);
  assert.ok(f.writes.every(w=>w.filters.org_id==='company-a' && w.filters.id==='entry-a'));
});
for (const [name,role,org,active] of [['other-company owner','owner','company-b',true],['crew member','crew','company-a',true],['inactive owner','owner','company-a',false]]) {
  test(`${name} cannot administer the entry`,async()=>{
    const f=fixture(role,org,active);
    await assert.rejects(authorizeRequest(request(),f.client,'entry-a'),/Company manager/);
    assert.equal(f.writes.length,0);
  });
}
test('a private admin-token header alone is not authorization', async () => {
  const f=fixture();
  await assert.rejects(authorizeRequest(new Request('https://example.invalid',{headers:{'x-admin-token':'arbitrary'}}),f.client,'entry-a'),/Missing authorization/);
  assert.equal(f.writes.length,0);
});
