import fs from 'node:fs';
import vm from 'node:vm';
import ts from 'typescript';
import assert from 'node:assert/strict';
import test from 'node:test';

function fixture(outcome) {
  const module={exports:{}}; const calls=[];
  const code=ts.transpileModule(fs.readFileSync('src/lib/project-workspace.ts','utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText;
  vm.runInNewContext(code,{module,exports:module.exports,console:{error(){}},require(name){
    if(name==='react') return {cache:fn=>fn};
    if(name==='@/lib/auth') return {requireMember:async()=>({})};
    if(name==='@/lib/supabase/server') return {createClient:async()=>({rpc:async(name,args)=>{calls.push({name,args});return outcome;}})};
    throw Error(`Unexpected import: ${name}`);
  }});
  return {previews:module.exports.getProjectPreviews,calls};
}
test('failed thumbnail RPC returns empty previews instead of failing the page',async()=>{
  const f=fixture({data:null,error:{message:'unavailable'}});
  assert.equal(Object.keys(await f.previews(['project-a'])).length,0);
  assert.equal(f.calls.length,1);
  assert.equal(f.calls[0].name,'project_directory_previews');
});
test('empty projects do not query and successful previews stay project-scoped',async()=>{
  const f=fixture({data:[{project_id:'project-a',id:'photo-a',media_type:'image'}],error:null});
  await f.previews([]);assert.equal(f.calls.length,0);
  const result=await f.previews(['project-a']);
  assert.equal(result['project-a'][0].id,'photo-a');
  assert.equal(result['project-b'],undefined);
  assert.equal(f.calls[0].args.requested_ids[0],'project-a');
});
