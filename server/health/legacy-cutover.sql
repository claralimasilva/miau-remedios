-- Candidate cutover, ONLY for an isolated test database.
-- No data deletion or migration is performed by this script.
-- Existing app ownership policies stay untouched.
BEGIN;
CREATE POLICY miau_health_legacy_block ON public.miau_backups
AS RESTRICTIVE FOR ALL TO anon, authenticated
USING (app_id IS DISTINCT FROM 'miau-remedios')
WITH CHECK (app_id IS DISTINCT FROM 'miau-remedios');

-- Legacy preview/import is a trusted gateway operation. The authenticated
-- client must first decrypt and validate the legacy envelope locally.
-- The server cannot distinguish encrypted legacy tombstones by itself.
CREATE FUNCTION miau_health_private.legacy_preview(u uuid,s uuid,d uuid,token text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $body$
DECLARE r record;
BEGIN
  PERFORM miau_health_private.operate(u,s,d,token,'read');
  SELECT revision,payload INTO r FROM public.miau_backups
    WHERE user_id=u AND app_id='miau-remedios' FOR SHARE;
  IF NOT FOUND THEN RETURN NULL; END IF;
  IF r.revision<1 OR NOT miau_health_private.valid_envelope(r.payload) THEN
    RAISE EXCEPTION 'unsupported legacy backup' USING ERRCODE='22023';
  END IF;
  RETURN jsonb_build_object('revision',r.revision,'payload',r.payload,
    'fingerprint',encode(sha256(convert_to(r.payload::text,'UTF8')),'hex'));
END $body$;

-- Explicit, one-time conversion after client verification. A legacy
-- tombstone becomes a new tombstone, never a normal backup. New snapshot
-- ciphertext must bind revision old+1 in its encrypted content.
-- Neither this nor the preview function is exposed via PostgREST.
CREATE FUNCTION miau_health_private.legacy_import(
  u uuid,s uuid,d uuid,token text,old_revision bigint,fingerprint text,
  is_deleted boolean,envelope jsonb
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $body$
DECLARE r record;
DECLARE current_state jsonb;
BEGIN
  current_state := miau_health_private.operate(u,s,d,token,'read');
  IF current_state->>'revision' IS DISTINCT FROM '0' THEN
    RAISE EXCEPTION 'new backup already exists' USING ERRCODE='40001';
  END IF;
  SELECT revision,payload INTO r FROM public.miau_backups
    WHERE user_id=u AND app_id='miau-remedios' FOR UPDATE;
  IF NOT FOUND OR old_revision IS DISTINCT FROM r.revision
    OR fingerprint IS DISTINCT FROM encode(sha256(convert_to(r.payload::text,'UTF8')),'hex')
    THEN RAISE EXCEPTION 'legacy revision conflict' USING ERRCODE='40001'; END IF;
  IF old_revision<1 OR old_revision>=9007199254740991
    OR NOT miau_health_private.valid_envelope(r.payload)
    OR is_deleted IS NULL
    OR (is_deleted AND envelope IS NOT NULL)
    OR (NOT is_deleted AND NOT miau_health_private.valid_envelope(envelope)) THEN
    RAISE EXCEPTION 'invalid import' USING ERRCODE='22023';
  END IF;
  UPDATE miau_health_private.state SET revision=old_revision+1,
    deleted=is_deleted,deleted_at=CASE WHEN is_deleted THEN clock_timestamp() ELSE NULL END,
    payload=envelope WHERE user_id=u;
  -- Atomic replacement: failure rolls back both operations.
  DELETE FROM public.miau_backups WHERE user_id=u AND app_id='miau-remedios';
  RETURN jsonb_build_object('revision',old_revision+1);
END $body$;

REVOKE ALL ON FUNCTION miau_health_private.legacy_preview(uuid,uuid,uuid,text)
  FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION miau_health_private.legacy_import(uuid,uuid,uuid,text,bigint,text,boolean,jsonb)
  FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION miau_health_private.legacy_preview(uuid,uuid,uuid,text) TO miau_health_gateway;
GRANT EXECUTE ON FUNCTION miau_health_private.legacy_import(uuid,uuid,uuid,text,bigint,text,boolean,jsonb) TO miau_health_gateway;

-- No silent first upload over an unmigrated legacy backup. A global
-- revocation also needs to remove its legacy ciphertext. Both changes
-- run in the same transaction as the dedicated state operation.
CREATE FUNCTION miau_health_private.guard_legacy_state()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $body$
BEGIN
  IF NEW.consent_version=0 AND OLD.consent_version<>0 THEN
    DELETE FROM public.miau_backups WHERE user_id=NEW.user_id AND app_id='miau-remedios';
  ELSIF NEW.revision=1 AND OLD.revision=0 AND EXISTS (
    SELECT 1 FROM public.miau_backups WHERE user_id=NEW.user_id AND app_id='miau-remedios'
  ) THEN
    RAISE EXCEPTION 'legacy migration required' USING ERRCODE='40001';
  END IF;
  RETURN NEW;
END $body$;
CREATE TRIGGER guard_legacy_state BEFORE UPDATE ON miau_health_private.state
FOR EACH ROW EXECUTE FUNCTION miau_health_private.guard_legacy_state();
REVOKE ALL ON FUNCTION miau_health_private.guard_legacy_state() FROM PUBLIC,anon,authenticated,service_role;

-- Handle global withdrawal even before first enrollment or if the device
-- was lost. The trusted gateway already checks fresh password.
CREATE FUNCTION miau_health_private.purge_legacy_on_revoke(u uuid,s uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $body$
DECLARE old_rev bigint;
BEGIN
  PERFORM miau_health_private.lock_session(u,s);
  SELECT revision INTO old_rev FROM public.miau_backups
    WHERE user_id=u AND app_id='miau-remedios' FOR UPDATE;
  IF FOUND THEN
    IF old_rev<1 OR old_rev>=9007199254740991 THEN
      RAISE EXCEPTION 'invalid legacy revision' USING ERRCODE='22023';
    END IF;
    -- Preserve a monotonic empty marker even when no enrollment exists.
    INSERT INTO miau_health_private.state(user_id,revision,deleted,deleted_at,revoked_at)
      VALUES(u,old_rev+1,true,clock_timestamp(),clock_timestamp())
      ON CONFLICT(user_id) DO UPDATE SET
        revision=greatest(state.revision,old_rev)+1,
        consent_version=0,deleted=true,payload=NULL,
        deleted_at=clock_timestamp(),revoked_at=clock_timestamp();
    DELETE FROM public.miau_backups WHERE user_id=u AND app_id='miau-remedios';
  END IF;
  RETURN miau_health_private.revoke_account(u,s);
END $body$;
REVOKE ALL ON FUNCTION miau_health_private.purge_legacy_on_revoke(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION miau_health_private.purge_legacy_on_revoke(uuid,uuid) TO miau_health_gateway;
COMMIT;
