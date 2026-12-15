import test from 'node:test';
import assert from 'node:assert/strict';
import {createDeleteAccountHandler} from './delete-account.mjs';
function setup(overrides={}) {
  const calls=[];
  const handler=createDeleteAccountHandler({
    authenticate:async token=> token==='valid'?{id:'account-a',email:'synthetic@example.invalid'}:null,
    reauthenticate:async (u,p)=>p==='correct'?{id:u.id,token:'fresh'}:null,
    revokeSessions:async token=>{calls.push(['revoke',token]);return true;},
    deleteUser:async id=>{calls.push(['delete',id]);return true;},
    ...overrides,
  });
  const send=(body,token='valid')=>handler(new Request('https://example.invalid/delete',{
    method:'POST',headers:{authorization:'Bearer '+token,'content-type':'application/json'},body:JSON.stringify(body),
  }));
  return {calls,send};
}
const valid={confirm:'EXCLUIR CONTA MIAU',password:'correct'};
test('revoke before deleting only authenticated account',async()=>{
 const {calls,send}=setup();
 const r=await send(valid);
 assert.equal(r.status,200);assert.deepEqual(await r.json(),{deleted:true});
 assert.deepEqual(calls,[['revoke','fresh'],['delete','account-a']]);
});
test('reject body identity, invalid token, wrong password and mismatched reauth',async()=>{
 const {calls,send}=setup();
 assert.equal((await send({...valid,userId:'other'})).status,400);
 assert.equal((await send(valid,'bad')).status,401);
 assert.equal((await send({...valid,password:'wrong'})).status,403);
 assert.equal(calls.length,0);
 const mismatch=setup({reauthenticate:async()=>({id:'other',token:'fresh'})});
 assert.equal((await mismatch.send(valid)).status,403);
 assert.equal(mismatch.calls.length,0);
});
test('failed session revocation prevents deletion; failed deletion not reported as success',async()=>{
 const a=setup({revokeSessions:async()=>false});
 assert.equal((await a.send(valid)).status,503);assert.equal(a.calls.length,0);
 const b=setup({deleteUser:async()=>false});
 const r=await b.send(valid);assert.equal(r.status,502);
 assert.deepEqual(b.calls,[['revoke','fresh']]);
});
