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
generic errors. No server database credentials may reach a client. The SQL core grants only the dedicated gateway role access to the enrollment, operations and revocation functions.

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

## Cliente Android experimental

O transporte ativo passa pelo gateway dedicado. Em debug, o envio exige `MIAU_HEALTH_CLOUD_DEBUG=true`, `MIAU_HEALTH_TEST_ORIGIN=https://<projeto-de-teste>.supabase.co` e `MIAU_HEALTH_TEST_KEY=sb_publishable_...`. Nunca usar o projeto compartilhado de produção; configuração incompleta bloqueia requisições. O APK deve usar apenas conta e dados fictícios, de preferência instalação limpa. A sessão de teste usa namespace próprio. Preparar chave e consentimento, autorizar dispositivo com senha, fazer backup/restauração, revogar globalmente e testar falha de rede. O endpoint de teste deve ser montado como `miau-health`; usar role dedicada, secret de conexão e TLS. Ainda não implantado nem validado contra Supabase real. O gateway e seus contratos são testados separadamente. A política de revogação global é experimental e depende de aprovação para release.

Global withdrawal now uses fresh reauthentication and an idempotent account-level operation, so a replacement device can confirm withdrawal without a previously issued capability. An offline attempt stops local sync first. The database keeps consent timestamps and an empty tombstone. A local credential can be forgotten independently; that does not imply remote revocation.

The existing shared delete-miau-account endpoint was inspected read-only. It verifies the caller and password, then deletes that user, but does not explicitly call global logout first. The private health state uses cascading foreign keys and locks the account and session while processing. Explicit global logout and the shared endpoint's real deletion race still need cross-app validation before production changes; no real account was used.
