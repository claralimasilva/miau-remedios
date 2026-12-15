import test from 'node:test';
import assert from 'node:assert/strict';
import { createHealthHandler } from './gateway.mjs';
const userId = '00000000-0000-4000-8000-00000000000a';
const sessionId = '10000000-0000-4000-8000-00000000000a';
const id = '30000000-0000-4000-8000-00000000000a';
const token = 'a'.repeat(64);
function fixture(overrides = {}) {
  const calls = [];
  const handler = createHealthHandler({
    authenticate: async (jwt) => jwt === 'valid' ? { userId, sessionId } : null,
    reauthenticate: async (_, password) => password === 'synthetic',
    newDevice: () => ({ id, token }),
    enroll: async (...args) => { calls.push(args); },
    operate: async (...args) => { calls.push(args); return { revision: 1 }; },
    revokeAccount: async (identity) => { calls.push([identity]); return { revoked: true }; },
    legacyPreview: async (...args) => { calls.push(args); return null; },
    legacyImport: async (...args) => { calls.push(args); return {revision:8}; },
    ...overrides,
  });
  const send = (body, jwt = 'valid') => handler(new Request('https://example.invalid/health', {
    method: 'POST', headers: { authorization: 'Bearer ' + jwt, 'content-type': 'application/json' },
    body: JSON.stringify(body),
  }));
  return { calls, send };
}
test('invalid JWT and body identity cannot reach database', async () => {
  const { calls, send } = fixture();
  assert.equal((await send({ action: 'read', deviceId: id, deviceToken: token }, 'invalid')).status, 401);
  assert.equal((await send({ action: 'read', deviceId: id, deviceToken: token, userId: 'other' })).status, 400);
  assert.equal(calls.length, 0);
});
test('enrollment requires explicit consent and fresh password', async () => {
  const { calls, send } = fixture();
  const body = { action: 'enroll', password: 'synthetic', consentVersion: 1, confirmed: true };
  assert.equal((await send({ ...body, confirmed: false })).status, 400);
  assert.equal((await send({ ...body, password: 'wrong' })).status, 403);
  const response = await send(body);
  assert.equal(response.status, 201);
  assert.equal(response.headers.get('cache-control'), 'no-store');
  assert.deepEqual(await response.json(), { deviceId: id, deviceToken: token });
  assert.deepEqual(calls, [[{ userId, sessionId }, { id, token }, 1]]);
});
test('write requires revision; destructive operations require confirmation', async () => {
  const { calls, send } = fixture();
  const body = { deviceId: id, deviceToken: token };
  assert.equal((await send({ ...body, action: 'write', envelope: {} })).status, 400);
  assert.equal((await send({ ...body, action: 'delete', expectedRevision: 1 })).status, 400);
  assert.equal((await send({ ...body, action: 'revoke' })).status, 400);
  assert.equal((await send({ ...body, action: 'delete', expectedRevision: 1, confirmed: true })).status, 200);
  assert.deepEqual(calls[0][0], { userId, sessionId });
});
test('database failures are sanitized and CAS maps to HTTP 409', async () => {
  const { send } = fixture({ operate: async () => { throw Object.assign(new Error('private data'), { code: '40001' }); } });
  const response = await send({ action: 'read', deviceId: id, deviceToken: token });
  assert.equal(response.status, 409);
  assert.deepEqual(await response.json(), { error: 'conflict' });
});

test('global withdrawal from a replacement device requires fresh authentication', async () => {
  const { calls, send } = fixture();
  const body = { action: 'revoke_account', password: 'synthetic', confirmed: true };
  assert.equal((await send({ ...body, confirmed: false })).status, 400);
  assert.equal((await send({ ...body, password: 'wrong' })).status, 403);
  const response = await send(body);
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), { revoked: true });
  assert.deepEqual(calls, [[{ userId, sessionId }]]);
});

test('legacy import requires exact revision, fingerprint and confirmation',async()=>{
 const {calls,send}=fixture();
 const device={deviceId:id,deviceToken:token};
 const preview=await send({...device,action:'legacy_preview'});
 assert.deepEqual(await preview.json(),{legacy:null});
 const body={...device,action:'legacy_import',expectedRevision:7,fingerprint:'b'.repeat(64),deleted:true,envelope:null,confirmed:true};
 assert.equal((await send({...body,confirmed:false})).status,400);
 assert.equal((await send({...body,fingerprint:'bad'})).status,400);
 assert.equal((await send({...body,envelope:{}})).status,400);
 assert.equal((await send({...device,action:'revoke',confirmed:true})).status,400);
 assert.equal((await send(body)).status,200);
 assert.equal(calls.length,2);
 assert.deepEqual(calls[1][0],{userId,sessionId});
});
