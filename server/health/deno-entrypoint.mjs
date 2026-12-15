// Candidate Deno entrypoint, NOT deployed. Use a dedicated LOGIN role
// granted miau_health_gateway (not postgres/service_role), TLS and a pooler.
// Pin dependency; generate/check deno.lock before deployment.
import postgres from 'npm:postgres@3.4.3';
import { createHealthHandler } from './gateway.mjs';
const origin = Deno.env.get('MIAU_AUTH_URL')?.replace(/\/$/, '');
const apiKey = Deno.env.get('MIAU_AUTH_PUBLISHABLE_KEY');
const connection = Deno.env.get('MIAU_HEALTH_DATABASE_URL');
if (!origin || !origin.startsWith('https://') || !apiKey || !connection) throw new Error('Missing server configuration');
const sql = postgres(connection, { ssl: 'verify-full', prepare: false, max: 1, connect_timeout: 5, idle_timeout: 20 });
const auth = (path, options = {}) => fetch(origin + '/auth/v1/' + path, {
  ...options, redirect: 'error', signal: AbortSignal.timeout(10000),
  headers: { apikey: apiKey, 'content-type': 'application/json', ...options.headers },
});
function claimsOf(token) {
  const part = token.split('.')[1];
  if (!part) return null;
  try { return JSON.parse(atob(part.replace(/-/g, '+').replace(/_/g, '/'))); }
  catch { return null; }
}
async function authenticate(token) {
  // The Auth endpoint verifies the token. Never trust decoded claims alone.
  const response = await auth('user', { headers: { authorization: 'Bearer ' + token } });
  if (!response.ok) return null;
  const user = await response.json();
  const claims = claimsOf(token);
  if (!claims || claims.sub !== user.id || claims.iss !== origin + '/auth/v1' ||
      claims.aud !== 'authenticated' || claims.role !== 'authenticated' ||
      !Number.isFinite(claims.exp) || claims.exp <= Date.now() / 1000 ||
      user.is_anonymous === true || typeof claims.session_id !== 'string') return null;
  // If MFA is configured, require an AAL2 session for enrollment.
  const requiresMfa = Array.isArray(user.factors) && user.factors.some((f) => f.status === 'verified');
  return { userId: user.id, sessionId: claims.session_id, email: user.email,
    canEnroll: !requiresMfa || claims.aal === 'aal2' };
}
async function reauthenticate(identity, password) {
  if (!identity.canEnroll || !identity.email) return false;
  const response = await auth('token?grant_type=password', {
    method: 'POST', body: JSON.stringify({ email: identity.email, password }),
  });
  if (!response.ok) return false;
  const fresh = await response.json();
  if (typeof fresh.access_token !== 'string') return false;
  // Do not leave an extra temporary session active.
  const logout = await auth('logout?scope=local', {
    method: 'POST', headers: { authorization: 'Bearer ' + fresh.access_token },
  });
  return logout.ok && fresh.user?.id === identity.userId;
}
Deno.serve(createHealthHandler({
  authenticate, reauthenticate,
  newDevice: () => ({
    id: crypto.randomUUID(),
    token: Array.from(crypto.getRandomValues(new Uint8Array(32)), (n) => n.toString(16).padStart(2, '0')).join(''),
  }),
  enroll: async (identity, device, version) => {
    await sql`select miau_health_private.enroll(${identity.userId}::uuid,${identity.sessionId}::uuid,${device.id}::uuid,${device.token},${version}::integer)`;
  },
  revokeAccount: async (identity) => {
    const rows = await sql`select miau_health_private.purge_legacy_on_revoke(${identity.userId}::uuid,${identity.sessionId}::uuid) as result`;
    return rows[0].result;
  },
  legacyPreview: async (identity, device) => {
    const rows = await sql`select miau_health_private.legacy_preview(${identity.userId}::uuid,${identity.sessionId}::uuid,${device.id}::uuid,${device.token}) as result`;
    return rows[0].result;
  },
  legacyImport: async (identity, input) => {
    const rows = await sql`select miau_health_private.legacy_import(${identity.userId}::uuid,${identity.sessionId}::uuid,${input.id}::uuid,${input.token},${input.expected}::bigint,${input.fingerprint},${input.deleted}::boolean,${input.envelope===null?null:JSON.stringify(input.envelope)}::jsonb) as result`;
    return rows[0].result;
  },
  operate: async (identity, input) => {
    const rows = await sql`select miau_health_private.operate(${identity.userId}::uuid,${identity.sessionId}::uuid,${input.id}::uuid,${input.token},${input.action},${input.expected}::bigint,${input.envelope === null ? null : JSON.stringify(input.envelope)}::jsonb) as result`;
    return rows[0].result;
  },
}));
