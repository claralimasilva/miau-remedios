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
