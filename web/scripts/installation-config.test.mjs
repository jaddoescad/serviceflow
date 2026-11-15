import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';
import test from 'node:test';
import ts from 'typescript';

function fixture(env={}) {
  let clientCalls=0;
  class Response {
    constructor(body,options={}) {this.body=body;this.status=options.status??200;this.cookies={getAll:()=>[],set(){}};}
    static next(){return new Response('next');}
    static rewrite(url){return new Response(url.pathname,{status:200});}
    static redirect(url){return new Response(url.pathname,{status:307});}
  }
  const module={exports:{}};
  const code=ts.transpileModule(readFileSync('src/lib/supabase/middleware.ts','utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}}).outputText;
  vm.runInNewContext(code,{module,exports:module.exports,process:{env},console,require(name){
    if(name==='next/server')return{NextResponse:Response};
    if(name==='@supabase/ssr')return{createServerClient(){clientCalls++;return{auth:{getClaims:async()=>({data:null,error:null})}};}};
    throw Error(name);
  }});
  return {update:module.exports.updateSession,calls:()=>clientCalls};
}
function request(path) {return {nextUrl:{pathname:path,clone:()=>new URL('http://localhost'+path)},cookies:{getAll:()=>[]}};}
test('missing backend permits legal pages but refuses application and token routes',async()=>{
  const f=fixture();
  for(const path of ['/about','/privacy','/terms'])assert.equal((await f.update(request(path))).status,200);
  assert.equal((await f.update(request('/'))).body,'/about');
  for(const path of ['/login','/projects','/p/token','/api/photos/download'])assert.equal((await f.update(request(path))).status,503);
  assert.equal(f.calls(),0);
});
test('configured installation retains authentication redirects',async()=>{
  const f=fixture({NEXT_PUBLIC_SUPABASE_URL:'https://example.invalid',NEXT_PUBLIC_SUPABASE_ANON_KEY:'test'});
  const result=await f.update(request('/projects'));
  assert.equal(result.status,307);assert.equal(result.body,'/login');assert.equal(f.calls(),1);
});
