-- Synthetic legacy rows only, after core/fixture and before account cascade tests.
BEGIN;
INSERT INTO public.miau_backups(user_id,app_id,payload,revision) VALUES
('00000000-0000-4000-8000-00000000000a','miau-remedios','{"version":1,"algorithm":"AES-256-GCM","nonce":"AAAAAAAAAAAAAAAA","tag":"AAAAAAAAAAAAAAAAAAAAAA==","ciphertext":"YWJj"}',7),
('00000000-0000-4000-8000-00000000000b','miau-remedios','{"version":1,"algorithm":"AES-256-GCM","nonce":"AAAAAAAAAAAAAAAA","tag":"AAAAAAAAAAAAAAAAAAAAAA==","ciphertext":"YWJj"}',9);
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-4000-8000-00000000000a',true);
DO $body$
BEGIN
  IF EXISTS(SELECT 1 FROM public.miau_backups WHERE app_id='miau-remedios') THEN RAISE EXCEPTION 'legacy exposed'; END IF;
  IF NOT EXISTS(SELECT 1 FROM public.miau_backups WHERE app_id='miau-treino') THEN RAISE EXCEPTION 'other app blocked'; END IF;
  UPDATE public.miau_backups SET payload='{"updated":true}' WHERE app_id='miau-treino';
  IF NOT FOUND THEN RAISE EXCEPTION 'other app update blocked'; END IF;
  UPDATE public.miau_backups SET payload='{}' WHERE app_id='miau-remedios';
  IF FOUND THEN RAISE EXCEPTION 'legacy write allowed'; END IF;
  DELETE FROM public.miau_backups WHERE app_id='miau-remedios';
  IF FOUND THEN RAISE EXCEPTION 'legacy delete allowed'; END IF;
  BEGIN
    INSERT INTO public.miau_backups(user_id,app_id,payload) VALUES(auth.uid(),'miau-remedios','{}');
    RAISE EXCEPTION 'legacy insert allowed';
  EXCEPTION WHEN insufficient_privilege THEN NULL; END;
  BEGIN
    UPDATE public.miau_backups SET app_id='miau-remedios' WHERE app_id='miau-treino';
    RAISE EXCEPTION 'app reassignment allowed';
  EXCEPTION WHEN insufficient_privilege THEN NULL; END;
  INSERT INTO public.miau_backups(user_id,app_id,payload) VALUES(auth.uid(),'miau-croche','{}');
  DELETE FROM public.miau_backups WHERE app_id='miau-croche';
  IF NOT FOUND THEN RAISE EXCEPTION 'other app delete blocked'; END IF;
END $body$;
RESET ROLE;
SET LOCAL ROLE miau_health_gateway;
DO $body$
DECLARE
 a uuid:='00000000-0000-4000-8000-00000000000a';
 b uuid:='00000000-0000-4000-8000-00000000000b';
 sa uuid:='10000000-0000-4000-8000-00000000000a';
 sb uuid:='10000000-0000-4000-8000-00000000000b';
 d uuid:='30000000-0000-4000-8000-00000000000a';
 t text:=repeat('a',64);
 r jsonb;
 good jsonb:='{"version":1,"algorithm":"AES-256-GCM","nonce":"AAAAAAAAAAAAAAAA","tag":"AAAAAAAAAAAAAAAAAAAAAA==","ciphertext":"YWJj"}';
BEGIN
  PERFORM miau_health_private.enroll(a,sa,d,t,1);
  BEGIN
    PERFORM miau_health_private.operate(a,sa,d,t,'write',0,good);
    RAISE EXCEPTION 'silent migration bypass';
  EXCEPTION WHEN serialization_failure THEN NULL; END;
  r:=miau_health_private.legacy_preview(a,sa,d,t);
  IF r->>'revision' IS DISTINCT FROM '7' OR r->'payload' IS DISTINCT FROM good THEN RAISE EXCEPTION 'legacy preview mismatch'; END IF;
  BEGIN
    PERFORM miau_health_private.legacy_preview(a,sb,d,t);
    RAISE EXCEPTION 'cross-account legacy preview';
  EXCEPTION WHEN insufficient_privilege THEN NULL; END;
  BEGIN
    PERFORM miau_health_private.legacy_import(a,sa,d,t,7,'wrong',false,good);
    RAISE EXCEPTION 'stale fingerprint accepted';
  EXCEPTION WHEN serialization_failure THEN NULL; END;
  PERFORM miau_health_private.legacy_import(a,sa,d,t,7,r->>'fingerprint',false,good);
  r:=miau_health_private.operate(a,sa,d,t,'read');
  IF r->>'revision' IS DISTINCT FROM '8' OR r->'payload' IS DISTINCT FROM good THEN RAISE EXCEPTION 'legacy conversion failed'; END IF;
  PERFORM miau_health_private.purge_legacy_on_revoke(b,sb);
  PERFORM miau_health_private.purge_legacy_on_revoke(b,sb);
END $body$;
RESET ROLE;
DO $body$
BEGIN
  IF EXISTS(SELECT 1 FROM public.miau_backups WHERE app_id='miau-remedios') THEN RAISE EXCEPTION 'legacy remains after import/revoke'; END IF;
  IF NOT EXISTS(SELECT 1 FROM public.miau_backups WHERE app_id='miau-treino' AND payload='{"updated":true}') THEN RAISE EXCEPTION 'other app changed'; END IF;
  IF NOT EXISTS(SELECT 1 FROM miau_health_private.state WHERE user_id='00000000-0000-4000-8000-00000000000b' AND revision=10 AND deleted AND payload IS NULL) THEN RAISE EXCEPTION 'legacy withdrawal failed'; END IF;
END $body$;
ROLLBACK;
