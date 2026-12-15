\set ON_ERROR_STOP on
DO $$
BEGIN
  IF has_schema_privilege('authenticated','miau_health_private','USAGE')
    OR has_schema_privilege('anon','miau_health_private','USAGE')
    OR has_schema_privilege('service_role','miau_health_private','USAGE')
    OR has_table_privilege('miau_health_gateway','miau_health_private.state','SELECT')
    OR has_function_privilege('authenticated','miau_health_private.operate(uuid,uuid,uuid,text,text,bigint,jsonb)','EXECUTE')
    THEN RAISE EXCEPTION 'excess privilege'; END IF;
END $$;
SET ROLE miau_health_gateway;
DO $$
DECLARE
 a uuid := '00000000-0000-4000-8000-00000000000a';
 b uuid := '00000000-0000-4000-8000-00000000000b';
 sa uuid := '10000000-0000-4000-8000-00000000000a';
 sb uuid := '10000000-0000-4000-8000-00000000000b';
 expired uuid := '20000000-0000-4000-8000-00000000000a';
 da uuid := '30000000-0000-4000-8000-00000000000a';
 db uuid := '30000000-0000-4000-8000-00000000000b';
 ta text := repeat('a',64);
 tb text := repeat('b',64);
 good jsonb := '{"version":1,"algorithm":"AES-256-GCM","nonce":"AAAAAAAAAAAAAAAA","tag":"AAAAAAAAAAAAAAAAAAAAAA==","ciphertext":"YWJj"}';
 r jsonb;
BEGIN
  BEGIN
    PERFORM miau_health_private.enroll(a,expired,da,ta,1);
    RAISE EXCEPTION 'expired session accepted';
  EXCEPTION WHEN insufficient_privilege THEN NULL; END;
  PERFORM miau_health_private.enroll(a,sa,da,ta,1);
  PERFORM miau_health_private.enroll(b,sb,db,tb,1);
  BEGIN
    PERFORM miau_health_private.operate(a,sb,da,ta,'read');
    RAISE EXCEPTION 'cross-account session accepted';
  EXCEPTION WHEN insufficient_privilege THEN NULL; END;
  BEGIN
    PERFORM miau_health_private.operate(a,sa,da,tb,'read');
    RAISE EXCEPTION 'wrong device token accepted';
  EXCEPTION WHEN insufficient_privilege THEN NULL; END;
  BEGIN
    PERFORM miau_health_private.operate(a,sa,da,ta,'write',0,'{"medications":[]}'::jsonb);
    RAISE EXCEPTION 'plaintext accepted';
  EXCEPTION WHEN invalid_parameter_value THEN NULL; END;
  r := miau_health_private.operate(a,sa,da,ta,'write',0,good);
  IF r->>'revision' IS DISTINCT FROM '1' THEN RAISE EXCEPTION 'first revision'; END IF;
  r := miau_health_private.operate(a,sa,da,ta,'read');
  IF r->'payload' IS DISTINCT FROM good THEN RAISE EXCEPTION 'restore mismatch'; END IF;
  r := miau_health_private.operate(b,sb,db,tb,'read');
  IF r->>'revision' IS DISTINCT FROM '0' THEN RAISE EXCEPTION 'account isolation'; END IF;
  BEGIN
    PERFORM miau_health_private.operate(a,sa,da,ta,'write',0,good);
    RAISE EXCEPTION 'stale write accepted';
  EXCEPTION WHEN serialization_failure THEN NULL; END;
  PERFORM miau_health_private.operate(a,sa,da,ta,'delete',1);
  r := miau_health_private.operate(a,sa,da,ta,'read');
  IF r->>'deleted' IS DISTINCT FROM 'true' OR r->'payload' IS DISTINCT FROM 'null'::jsonb
    THEN RAISE EXCEPTION 'tombstone retains payload'; END IF;
  BEGIN
    PERFORM miau_health_private.operate(a,sa,da,ta,'write',2,good);
    RAISE EXCEPTION 'implicit resurrection';
  EXCEPTION WHEN serialization_failure THEN NULL; END;
  PERFORM miau_health_private.operate(a,sa,da,ta,'recreate',2,good);
  PERFORM miau_health_private.revoke_account(a,sa);
  PERFORM miau_health_private.revoke_account(a,sa); -- retry must not increase revision
  BEGIN
    PERFORM miau_health_private.operate(a,sa,da,ta,'read');
    RAISE EXCEPTION 'revoked device accepted';
  EXCEPTION WHEN insufficient_privilege THEN NULL; END;
  da := '40000000-0000-4000-8000-00000000000a';
  ta := repeat('c',64);
  PERFORM miau_health_private.enroll(a,sa,da,ta,1);
  r := miau_health_private.operate(a,sa,da,ta,'read');
  IF r->>'revision' IS DISTINCT FROM '4' OR r->'payload' IS DISTINCT FROM 'null'::jsonb
    THEN RAISE EXCEPTION 'revocation did not purge'; END IF;
END $$;
RESET ROLE;
DELETE FROM auth.sessions WHERE id='10000000-0000-4000-8000-00000000000b';
SET ROLE miau_health_gateway;
DO $$
BEGIN
  BEGIN
    PERFORM miau_health_private.operate('00000000-0000-4000-8000-00000000000b','10000000-0000-4000-8000-00000000000b','30000000-0000-4000-8000-00000000000b',repeat('b',64),'read');
    RAISE EXCEPTION 'revoked session accepted';
  EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $$;
RESET ROLE;
DELETE FROM auth.users WHERE id='00000000-0000-4000-8000-00000000000a';
DO $$
BEGIN
  IF EXISTS(SELECT 1 FROM miau_health_private.state WHERE user_id='00000000-0000-4000-8000-00000000000a')
    OR EXISTS(SELECT 1 FROM miau_health_private.device WHERE user_id='00000000-0000-4000-8000-00000000000a')
    THEN RAISE EXCEPTION 'account cascade failed'; END IF;
  IF NOT EXISTS(SELECT 1 FROM public.miau_backups WHERE app_id='miau-treino' AND payload='{"fixture":true}'::jsonb)
    THEN RAISE EXCEPTION 'other app modified'; END IF;
END $$;
