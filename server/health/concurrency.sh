#!/usr/bin/env bash
set -euo pipefail
# Two independent clients with the same expected revision. Exactly one wins.
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
psql -X -v ON_ERROR_STOP=1 <<'SQL'
INSERT INTO auth.users VALUES ('00000000-0000-4000-8000-00000000000c');
INSERT INTO auth.sessions VALUES ('10000000-0000-4000-8000-00000000000c','00000000-0000-4000-8000-00000000000c',NULL);
SET ROLE miau_health_gateway;
SELECT miau_health_private.enroll('00000000-0000-4000-8000-00000000000c','10000000-0000-4000-8000-00000000000c','30000000-0000-4000-8000-00000000000c',repeat('c',64),1);
SQL
attempt() {
  psql -X -v ON_ERROR_STOP=1 >"$tmp/$1" 2>&1 <<'SQL'
SET ROLE miau_health_gateway;
BEGIN;
SELECT miau_health_private.operate('00000000-0000-4000-8000-00000000000c','10000000-0000-4000-8000-00000000000c','30000000-0000-4000-8000-00000000000c',repeat('c',64),'write',0,'{"version":1,"algorithm":"AES-256-GCM","nonce":"AAAAAAAAAAAAAAAA","tag":"AAAAAAAAAAAAAAAAAAAAAA==","ciphertext":"YWJj"}');
SELECT pg_sleep(0.3);
COMMIT;
SQL
}
attempt a & a=$!
attempt b & b=$!
ra=0; rb=0
wait "$a" || ra=$?
wait "$b" || rb=$?
if [[ "$ra" -eq 0 && "$rb" -ne 0 ]]; then grep -q 'revision conflict' "$tmp/b"
elif [[ "$rb" -eq 0 && "$ra" -ne 0 ]]; then grep -q 'revision conflict' "$tmp/a"
else echo 'Expected exactly one CAS winner'; exit 1; fi
[[ "$(psql -XAt -c "select revision from miau_health_private.state where user_id='00000000-0000-4000-8000-00000000000c'")" == 1 ]]

# Race between an in-flight write and account deletion. Use the same
# synthetic account from the CAS test. Neither order may resurrect data.
write_then_delete() {
  psql -X -v ON_ERROR_STOP=1 >"$tmp/write-delete" 2>&1 <<'SQL'
SET ROLE miau_health_gateway;
BEGIN;
SELECT miau_health_private.operate('00000000-0000-4000-8000-00000000000c','10000000-0000-4000-8000-00000000000c','30000000-0000-4000-8000-00000000000c',repeat('c',64),'write',1,'{"version":1,"algorithm":"AES-256-GCM","nonce":"AAAAAAAAAAAAAAAA","tag":"AAAAAAAAAAAAAAAAAAAAAA==","ciphertext":"YWJj"}');
SELECT pg_sleep(0.3);
COMMIT;
SQL
}
write_then_delete & writer=$!
psql -X -v ON_ERROR_STOP=1 -c "DELETE FROM auth.users WHERE id='00000000-0000-4000-8000-00000000000c'" >/dev/null
rw=0
wait "$writer" || rw=$?
if [[ "$rw" -ne 0 ]]; then grep -q 'unauthorized' "$tmp/write-delete"; fi
[[ "$(psql -XAt -c "select count(*) from miau_health_private.state where user_id='00000000-0000-4000-8000-00000000000c'")" == 0 ]]
[[ "$(psql -XAt -c "select count(*) from miau_health_private.device where user_id='00000000-0000-4000-8000-00000000000c'")" == 0 ]]
# A previously issued token/session cannot revive the removed account.
if psql -X -v ON_ERROR_STOP=1 >"$tmp/late-write" 2>&1 <<'SQL'
SET ROLE miau_health_gateway;
SELECT miau_health_private.operate('00000000-0000-4000-8000-00000000000c','10000000-0000-4000-8000-00000000000c','30000000-0000-4000-8000-00000000000c',repeat('c',64),'write',1,'{"version":1,"algorithm":"AES-256-GCM","nonce":"AAAAAAAAAAAAAAAA","tag":"AAAAAAAAAAAAAAAAAAAAAA==","ciphertext":"YWJj"}');
SQL
then echo 'Late write after deletion accepted'; exit 1; else grep -q 'unauthorized' "$tmp/late-write"; fi
