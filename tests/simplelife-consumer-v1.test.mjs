import test from 'node:test';
import assert from 'node:assert/strict';
import {canonicalRevocation,createSimpleLifeRevoker,canonicalSimpleLifeRequest,createSimpleLifeConsumer} from '../supabase/functions/aria-app-api-v3/simplelife-consumer-v1.mjs';
const now='2026-12-11T22:00:10.000Z',grantId='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',requestId='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',ariaUserId='cccccccc-cccc-4ccc-8ccc-cccccccccccc',model='meta/muse-ember-1.1:free';
const p={v:1,issuer:'simplelife-dev',audience:'aria-dev',grantId,subject:'a'.repeat(64),requestId,issuedAt:'2026-12-11T22:00:00.000Z',expiresAt:'2026-12-11T22:01:00.000Z',message:'Explain how to plan a day.',context:{scope:'tasks',count:2,truncated:false}};
const hex=x=>Array.from(new Uint8Array(x),b=>b.toString(16).padStart(2,'0')).join('');
async function setup(){
 const keys=await crypto.subtle.generateKey('Ed25519',true,['sign','verify']);let used=false,executed=0,finished=0;
 const sign=async x=>({request:x,signature:hex(await crypto.subtle.sign('Ed25519',keys.privateKey,new TextEncoder().encode(JSON.stringify(canonicalSimpleLifeRequest(x,now)))))});
 const opts={enabled:true,projectUrl:'https://kooelfiycieuarlgjonz.supabase.co',publicKeyHex:hex(await crypto.subtle.exportKey('raw',keys.publicKey)),approvedModel:model,clock:()=>now,
 routes:async()=>[{provider_id:'google',model_id:'paid',account_id:'paid',capability_status:'verified'},{provider_id:'openrouter',model_id:model,account_id:'acct_openrouter_primary',capability_status:'verified'}],
 claim:async x=>{assert.equal(x.grantId,grantId);assert.equal(x.scope,'tasks');if(used)return null;used=true;return {ariaUserId}},
 execute:async x=>{executed++;assert.equal(x.route.model_id,model);assert.equal(x.userId,ariaUserId);return {status:'succeeded',response:{content:'ARIA answer'},usage:{cost:0},metadata:{quota_accounting:'settled'}}},
 finish:async x=>{finished++;assert.equal(x.requestId,requestId)}};
 const post=(b,headers={})=>new Request('https://aria.example.invalid/integrations/simplelife/conversation',{method:'POST',headers:{'content-type':'application/json',...headers},body:JSON.stringify(b)});
 return {opts,sign,post,counts:()=>({executed,finished})};
}
test('canonical consumer reuses ARIA execution; atomic claim denies replay',async()=>{
 const {opts,sign,post,counts}=await setup(),h=createSimpleLifeConsumer(opts),body=await sign(p);
 const r=await h(post(body));assert.equal(r.status,200);assert.equal((await r.json()).text,'ARIA answer');
 assert.equal((await h(post(body))).status,403);assert.deepEqual(counts(),{executed:1,finished:1});
});
test('disabled, production, browser origin, invalid signature and missing approved model fail closed',async()=>{
 const {opts,sign,post,counts}=await setup(),body=await sign(p);
 assert.equal((await createSimpleLifeConsumer({...opts,enabled:false})(post(body))).status,403);
 assert.equal((await createSimpleLifeConsumer({...opts,projectUrl:'https://icuqsstxfdbvjytkhlog.supabase.co'})(post(body))).status,403);
 assert.equal((await createSimpleLifeConsumer(opts)(post(body,{origin:'https://simplelife.example.invalid'}))).status,403);
 assert.equal((await createSimpleLifeConsumer(opts)(post({...body,request:{...p,message:'tampered'}}))).status,403);
 assert.equal((await createSimpleLifeConsumer({...opts,routes:async()=>[]})(post(body))).status,503);
 assert.deepEqual(counts(),{executed:0,finished:0});
});
test('strict request schema rejects mission instructions as protocol fields, invalid count, expired or wrong issuer',()=>{
 for(const bad of [{...p,tool:'write'},{...p,context:{scope:'tasks',count:101,truncated:false}},{...p,issuer:'other'},{...p,expiresAt:p.issuedAt}])assert.throws(()=>canonicalSimpleLifeRequest(bad,now));
});

// The hosted isolated DEV App API must reject all unrelated entrypoints.
test('isolated App API has a DEV-only route fence before normal dispatch',async()=>{
 const {readFile}=await import('node:fs/promises');
 const api=await readFile(new URL('../supabase/functions/aria-app-api-v3/index.ts',import.meta.url),'utf8');
 const dispatch=api.indexOf('Deno.serve(async (req) =>');
 const signed=api.indexOf('if (internalPath.endsWith("/integrations/simplelife/conversation"))',dispatch);
 const fence=api.indexOf('if (SUPABASE_URL === "https://kooelfiycieuarlgjonz.supabase.co")',signed);
 const auth=api.indexOf('let user: any;',dispatch);
 assert.ok(dispatch>=0&&signed>dispatch&&fence>signed&&auth>fence);
 assert.ok(api.slice(fence,auth).includes('dev_route_unavailable'));
});

test('a response without verified zero cost and settled quota is not delivered',async()=>{for(const result of [{status:'succeeded',response:{content:'x'}},{status:'succeeded',response:{content:'x'},usage:{cost:0.01},metadata:{quota_accounting:'settled'}},{status:'succeeded',response:{content:'x'},usage:{cost:0},metadata:{quota_accounting:'reserved_settlement_pending'}}]){const {opts,sign,post}=await setup();let success;const h=createSimpleLifeConsumer({...opts,execute:async()=>result,finish:async x=>{success=x.success}});assert.equal((await h(post(await sign(p)))).status,503);assert.equal(success,false)}});

test('unapproved free models are rejected before quota or execution',async()=>{
 const {opts,sign,post,counts}=await setup();
 for(const approvedModel of ['nvidia/nemotron-3.5-lightning:free','unreviewed:free']){
  const h=createSimpleLifeConsumer({...opts,approvedModel,routes:async()=>{assert.fail('unexpected catalog lookup')}});
  assert.equal((await h(post(await sign(p)))).status,403);
 }
 assert.deepEqual(counts(),{executed:0,finished:0});
});

test('revocation authenticates its own scope, denies mutation, browser origins and stale signatures',async()=>{
 const keys=await crypto.subtle.generateKey('Ed25519',true,['sign','verify']);
 const x={v:1,issuer:p.issuer,audience:p.audience,action:'revoke',grantId,subject:p.subject,requestId,issuedAt:p.issuedAt,expiresAt:p.expiresAt};
 const payload=canonicalRevocation(x,now);
 assert.deepEqual(payload,[1,'simplelife-dev','aria-dev','revoke',grantId,p.subject,requestId,p.issuedAt,p.expiresAt]);
 const signature=hex(await crypto.subtle.sign('Ed25519',keys.privateKey,new TextEncoder().encode(JSON.stringify(payload))));
 let writes=0;
 const opts={projectUrl:'https://kooelfiycieuarlgjonz.supabase.co',publicKeyHex:hex(await crypto.subtle.exportKey('raw',keys.publicKey)),clock:()=>now,revoke:async()=>{writes++;return true}};
 const send=(request=x,headers={})=>new Request('https://example.invalid/revoke',{method:'POST',headers,body:JSON.stringify({request,signature})});
 const h=createSimpleLifeRevoker(opts);
 for(const bad of [p,{...x,grantId:ariaUserId},{...x,subject:'b'.repeat(64)},{...x,message:'hello'},{...x,action:'authorize'}])assert.equal((await h(send(bad))).status,403);
 assert.equal((await h(send(x,{origin:'https://example.invalid'}))).status,403);
 assert.equal((await createSimpleLifeRevoker({...opts,projectUrl:'https://example.invalid'})(send())).status,403);
 assert.equal((await createSimpleLifeRevoker({...opts,clock:()=>x.expiresAt})(send())).status,403);
 assert.equal(writes,0);
 assert.equal((await createSimpleLifeRevoker({...opts,revoke:async()=>false})(send())).status,403);
 assert.deepEqual(await (await h(send())).json(),{revoked:true,requestId});
 assert.equal(writes,1);
});
