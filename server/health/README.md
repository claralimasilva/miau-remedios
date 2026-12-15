# Health server candidate (not deployed)

Private SQL core and synthetic contract tests. No project credentials,
production data or network services are used by the CI job. This is NOT
a Supabase migration; do not apply directly to production.

The candidate gateway handler and Deno adapter are included. At deployment, verify JWT against
Supabase Auth (issuer, audience, signature, expiry, user and session ID),
require fresh reauthentication and explicit enrollment, generate a
cryptographically random 32-byte device capability, send it only over
TLS, store it in platform secure storage, and call the private SQL core
using a dedicated LOGIN role granted miau_health_gateway; never use postgres or service_role. Never accept a user or session ID from
the request body as trusted identity. Never log parameters or payloads.
An enrolled capability protects against another app merely having the
same account token, not against a compromised device or password.
A new enrollment must issue a fresh device ID and fresh token; never
reuse a revoked capability. Enforce request size/rate limits and return
generic errors. No server database credentials may reach a client. The SQL core grants only the dedicated gateway role access to two functions.

The proposed policy revokes all device grants and purges the remote
payload on global consent withdrawal, leaving a monotonic tombstone.
This differs from the current client and requires product approval
and client implementation. No existing backup is moved or erased.
For production cutover, integrate client RPC and authenticated revision
and deletion metadata, verify actual auth schema and grants, prevent
legacy direct writes to the shared health row (without changing other
apps), and migrate or explicitly restore any legacy debug backup.
Session existence check supplements JWT checks; real Supabase logout
and deletion races must be tested with fictitious accounts. The fixture
is not a substitute for actual Auth or concurrency tests.

The database core serializes per-account operations and uses revision
CAS. The CI tests exercise permission boundaries, wrong-account and
wrong-device attempts, expired/revoked sessions, malformed envelopes,
round-trip, stale revisions, tombstones, explicit recreation, consent
withdrawal, account cascade and unrelated app sentinel. AES integrity
is checked by the client, not by the database. CI also exercises two parallel CAS writes and mocked HTTP gateway contracts. Real gateway integration, real Supabase Auth, physical Android testing and
independent review remain mandatory release gates.
