// HTTP boundary for the private SQL core. Dependencies injected for tests.
// No secrets or user data are logged. Do not deploy before release approval.
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const hex = /^[0-9a-f]{64}$/;
const maxBody = 10 * 1024 * 1024;
const actions = new Set(['read', 'write', 'delete', 'recreate', 'disconnect_device']);
const reply = (status, data) => new Response(JSON.stringify(data), {
  status, headers: { 'content-type': 'application/json', 'cache-control': 'no-store' },
});
class RequestFailure extends Error {
  constructor(status) { super('request rejected'); this.status = status; }
}
async function readBody(request) {
  const declared = request.headers.get('content-length');
  if (declared !== null && Number(declared) > maxBody) throw new RequestFailure(413);
  if (!request.body) throw new RequestFailure(400);
  const reader = request.body.getReader();
  const chunks = [];
  let length = 0;
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      length += value.byteLength;
      if (length > maxBody) {
        await reader.cancel();
        throw new RequestFailure(413);
      }
      chunks.push(value);
    }
    const bytes = new Uint8Array(length);
    let offset = 0;
    for (const chunk of chunks) { bytes.set(chunk, offset); offset += chunk.byteLength; }
    const body = JSON.parse(new TextDecoder('utf-8', { fatal: true }).decode(bytes));
    if (!body || typeof body !== 'object' || Array.isArray(body)) throw new RequestFailure(400);
    return body;
  } catch (error) {
    if (error instanceof RequestFailure) throw error;
    throw new RequestFailure(400);
  } finally { reader.releaseLock(); }
}
const only = (body, keys) => Object.keys(body).every((key) => keys.includes(key));
export function createHealthHandler({ authenticate, reauthenticate, enroll, operate, newDevice, revokeAccount, legacyPreview, legacyImport }) {
  return async (request) => {
    try {
      if (request.method !== 'POST') return reply(405, { error: 'method' });
      if (request.headers.get('content-type')?.split(';')[0].trim() !== 'application/json') {
        return reply(415, { error: 'content_type' });
      }
      const bearer = /^Bearer ([^\s]+)$/i.exec(request.headers.get('authorization') ?? '');
      if (!bearer || bearer[1].length > 16384) return reply(401, { error: 'unauthorized' });
      const identity = await authenticate(bearer[1]);
      if (!identity || !uuid.test(identity.userId) || !uuid.test(identity.sessionId)) {
        return reply(401, { error: 'unauthorized' });
      }
      const body = await readBody(request);
      if (body.action === 'enroll') {
        if (!only(body, ['action', 'password', 'consentVersion', 'confirmed']) ||
            body.confirmed !== true || body.consentVersion !== 1 ||
            typeof body.password !== 'string' || !body.password || body.password.length > 1024) {
          return reply(400, { error: 'invalid_enrollment' });
        }
        if (!await reauthenticate(identity, body.password)) return reply(403, { error: 'unauthorized' });
        const device = await newDevice();
        if (!uuid.test(device.id) || !hex.test(device.token)) throw new Error('invalid generated capability');
        await enroll(identity, device, 1);
        return reply(201, { deviceId: device.id, deviceToken: device.token });
      }
      if (body.action === 'revoke_account') {
        if (!only(body, ['action', 'password', 'confirmed']) ||
            body.confirmed !== true || typeof body.password !== 'string' ||
            !body.password || body.password.length > 1024) {
          return reply(400, { error: 'confirmation_required' });
        }
        if (!await reauthenticate(identity, body.password)) return reply(403, { error: 'unauthorized' });
        return reply(200, await revokeAccount(identity));
      }
      if (['legacy_preview','legacy_import'].includes(body.action)) {
        if (!only(body, ['action','deviceId','deviceToken','expectedRevision','fingerprint','deleted','envelope','confirmed']) ||
            typeof body.deviceId !== 'string' || !uuid.test(body.deviceId) ||
            typeof body.deviceToken !== 'string' || !hex.test(body.deviceToken)) return reply(400,{error:'invalid_request'});
        const device={id:body.deviceId,token:body.deviceToken};
        if (body.action === 'legacy_preview') {
          if (!only(body,['action','deviceId','deviceToken'])) return reply(400,{error:'invalid_request'});
          return reply(200,{legacy:await legacyPreview(identity,device)});
        }
        if (body.confirmed!==true || !Number.isSafeInteger(body.expectedRevision) || body.expectedRevision<1 ||
            body.expectedRevision>=Number.MAX_SAFE_INTEGER || typeof body.fingerprint!=='string' || !hex.test(body.fingerprint) ||
            typeof body.deleted!=='boolean' || (body.deleted ? body.envelope!=null : !body.envelope || typeof body.envelope!=='object' || Array.isArray(body.envelope))) return reply(400,{error:'invalid_import'});
        return reply(200,await legacyImport(identity,{...device,expected:body.expectedRevision,fingerprint:body.fingerprint,deleted:body.deleted,envelope:body.envelope??null}));
      }
      if (!actions.has(body.action) || !only(body, ['action', 'deviceId', 'deviceToken', 'expectedRevision', 'envelope', 'confirmed']) ||
          typeof body.deviceId !== 'string' || !uuid.test(body.deviceId) ||
          typeof body.deviceToken !== 'string' || !hex.test(body.deviceToken)) {
        return reply(400, { error: 'invalid_request' });
      }
      const mutation = ['write', 'delete', 'recreate'].includes(body.action);
      if (mutation && (!Number.isSafeInteger(body.expectedRevision) || body.expectedRevision < 0)) {
        return reply(400, { error: 'invalid_revision' });
      }
      if (['delete', 'recreate', 'revoke', 'disconnect_device'].includes(body.action) && body.confirmed !== true) {
        return reply(400, { error: 'confirmation_required' });
      }
      if (['write','recreate'].includes(body.action)) {
        if (!body.envelope || typeof body.envelope !== 'object' || Array.isArray(body.envelope)) {
          return reply(400, { error: 'invalid_envelope' });
        }
      } else if (body.envelope !== undefined && body.envelope !== null) {
        return reply(400, { error: 'invalid_envelope' });
      }
      const result = await operate(identity, {
        id: body.deviceId, token: body.deviceToken, action: body.action,
        expected: mutation ? body.expectedRevision : null, envelope: body.envelope ?? null,
      });
      return reply(200, result);
    } catch (error) {
      if (error instanceof RequestFailure) return reply(error.status, { error: 'invalid_request' });
      if (error?.code === '42501') return reply(403, { error: 'unauthorized' });
      if (error?.code === '40001' || error?.code === '23505') return reply(409, { error: 'conflict' });
      if (error?.code === '22023') return reply(400, { error: 'invalid_request' });
      return reply(503, { error: 'unavailable' });
    }
  };
}
