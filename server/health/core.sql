-- Candidate server core. Run ONLY on isolated PostgreSQL/Supabase.
-- Not a migration; production integration and independent review are required.
-- A trusted gateway verifies JWT signature, issuer, expiry, subject and
-- session_id before calling. The gateway role is not available to app clients.
BEGIN;
CREATE ROLE miau_health_gateway NOLOGIN NOINHERIT;
CREATE SCHEMA miau_health_private;
REVOKE ALL ON SCHEMA miau_health_private FROM PUBLIC, anon, authenticated;
GRANT USAGE ON SCHEMA miau_health_private TO miau_health_gateway;

CREATE TABLE miau_health_private.state (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  revision bigint NOT NULL DEFAULT 0 CHECK (revision >= 0),
  consent_version integer NOT NULL DEFAULT 0 CHECK (consent_version >= 0),
  consented_at timestamptz,
  revoked_at timestamptz,
  deleted boolean NOT NULL DEFAULT true,
  deleted_at timestamptz,
  payload jsonb,
  CHECK ((deleted AND payload IS NULL) OR (NOT deleted AND payload IS NOT NULL))
);
CREATE TABLE miau_health_private.device (
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  device_id uuid NOT NULL,
  token_hash bytea NOT NULL CHECK (octet_length(token_hash) = 32),
  PRIMARY KEY (user_id, device_id)
);
ALTER TABLE miau_health_private.state ENABLE ROW LEVEL SECURITY;
ALTER TABLE miau_health_private.device ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON ALL TABLES IN SCHEMA miau_health_private
  FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION miau_health_private.valid_envelope(p jsonb)
RETURNS boolean LANGUAGE plpgsql IMMUTABLE SET search_path = '' AS $$
BEGIN
  IF p IS NULL OR jsonb_typeof(p) <> 'object' THEN RETURN false; END IF;
  IF NOT (p ?& ARRAY['version','algorithm','nonce','ciphertext','tag'])
    OR (p - ARRAY['version','algorithm','nonce','ciphertext','tag']) <> '{}'::jsonb
    OR p->'version' IS DISTINCT FROM '1'::jsonb
    OR p->'algorithm' IS DISTINCT FROM '"AES-256-GCM"'::jsonb
    OR jsonb_typeof(p->'nonce') IS DISTINCT FROM 'string'
    OR jsonb_typeof(p->'tag') IS DISTINCT FROM 'string'
    OR jsonb_typeof(p->'ciphertext') IS DISTINCT FROM 'string'
    THEN RETURN false; END IF;
  IF length(p->>'nonce') <> 16 OR length(p->>'tag') <> 24
    OR length(p->>'ciphertext') NOT BETWEEN 4 AND 9786712
    OR length(p->>'ciphertext') % 4 <> 0
    OR (p->>'nonce') !~ '^[A-Za-z0-9+/]{16}$'
    OR (p->>'tag') !~ '^[A-Za-z0-9+/]{22}==$'
    OR (p->>'ciphertext') !~ '^[A-Za-z0-9+/]+={0,2}$'
    THEN RETURN false; END IF;
  RETURN octet_length(decode(p->>'nonce','base64')) = 12
    AND octet_length(decode(p->>'tag','base64')) = 16
    AND octet_length(decode(p->>'ciphertext','base64')) <= 7340032;
EXCEPTION WHEN data_exception THEN RETURN false;
END $$;

-- Serialize state changes with account deletion; verify a live session.
CREATE FUNCTION miau_health_private.lock_session(u uuid, s uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  PERFORM 1 FROM auth.users WHERE id = u FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'unauthorized' USING ERRCODE='42501'; END IF;
  PERFORM 1 FROM auth.sessions WHERE id = s AND user_id = u
    AND (not_after IS NULL OR not_after > clock_timestamp()) FOR SHARE;
  IF NOT FOUND THEN RAISE EXCEPTION 'unauthorized' USING ERRCODE='42501'; END IF;
END $$;

-- Enrollment is a trusted gateway action ONLY after fresh password/MFA
-- verification and explicit consent. Device token is 32 random bytes, hex;
-- only its hash is stored. Not proof of an official APK.
CREATE FUNCTION miau_health_private.enroll(
  u uuid, s uuid, d uuid, token text, policy integer
) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  PERFORM miau_health_private.lock_session(u,s);
  IF d IS NULL OR token IS NULL OR token !~ '^[0-9a-f]{64}$'
    OR policy IS DISTINCT FROM 1 THEN
    RAISE EXCEPTION 'invalid enrollment' USING ERRCODE='22023';
  END IF;
  INSERT INTO miau_health_private.state(user_id,consent_version,consented_at)
    VALUES(u,policy,clock_timestamp()) ON CONFLICT(user_id)
    DO UPDATE SET consent_version=excluded.consent_version,
      consented_at=CASE WHEN state.consent_version=excluded.consent_version
        THEN state.consented_at ELSE excluded.consented_at END,
      revoked_at=NULL;
  -- No silent rotation: a new device ID and explicit enrollment are required.
  INSERT INTO miau_health_private.device VALUES(u,d,sha256(decode(token,'hex')));
END $$;

-- Trusted gateway must verify fresh credentials and explicit global consent
-- withdrawal before calling. No device capability is required. Idempotent,
-- including when the previous response was lost or the old device is gone.
CREATE FUNCTION miau_health_private.revoke_account(u uuid, s uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  PERFORM miau_health_private.lock_session(u,s);
  UPDATE miau_health_private.state SET consent_version=0,
    revoked_at=clock_timestamp(), revision=revision+1,deleted=true,
    deleted_at=clock_timestamp(),payload=NULL
    WHERE user_id=u AND (consent_version<>0 OR payload IS NOT NULL);
  DELETE FROM miau_health_private.device WHERE user_id=u;
  RETURN jsonb_build_object('revoked',true);
END $$;

-- Every operation checks live session, per-device credential and consent.
-- Return only the current user's state. No unconditional upserts.
CREATE FUNCTION miau_health_private.operate(
  u uuid, s uuid, d uuid, token text, action text,
  expected bigint DEFAULT NULL, envelope jsonb DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE st miau_health_private.state%ROWTYPE;
BEGIN
  PERFORM miau_health_private.lock_session(u,s);
  IF token IS NULL OR token !~ '^[0-9a-f]{64}$' OR NOT EXISTS (
    SELECT 1 FROM miau_health_private.device
    WHERE user_id=u AND device_id=d AND token_hash=sha256(decode(token,'hex'))
  ) THEN RAISE EXCEPTION 'unauthorized' USING ERRCODE='42501'; END IF;
  SELECT * INTO st FROM miau_health_private.state WHERE user_id=u FOR UPDATE;
  IF NOT FOUND OR st.consent_version <> 1 THEN
    RAISE EXCEPTION 'consent required' USING ERRCODE='42501';
  END IF;
  IF action = 'read' THEN
    RETURN jsonb_build_object('revision',st.revision,'deleted',st.deleted,'deleted_at',st.deleted_at,'payload',st.payload);
  ELSIF action = 'revoke' THEN
    -- Candidate policy: global revocation also removes cloud content and
    -- every device grant. A new explicit enrollment is necessary.
    RETURN miau_health_private.revoke_account(u,s);
  ELSIF action = 'disconnect_device' THEN
    DELETE FROM miau_health_private.device WHERE user_id=u AND device_id=d;
    RETURN jsonb_build_object('disconnected',true);
  ELSIF action IS NULL OR action NOT IN ('write','delete','recreate') THEN
    RAISE EXCEPTION 'invalid action' USING ERRCODE='22023';
  END IF;
  IF expected IS DISTINCT FROM st.revision THEN
    RAISE EXCEPTION 'revision conflict' USING ERRCODE='40001';
  END IF;
  IF action = 'delete' THEN
    IF envelope IS NOT NULL THEN RAISE EXCEPTION 'invalid deletion' USING ERRCODE='22023'; END IF;
    UPDATE miau_health_private.state SET revision=revision+1,deleted=true,deleted_at=clock_timestamp(),payload=NULL WHERE user_id=u;
  ELSE
    IF (action = 'recreate' AND (NOT st.deleted OR st.revision=0))
      OR (action = 'write' AND st.deleted AND st.revision>0) THEN
      RAISE EXCEPTION 'explicit recreation required' USING ERRCODE='40001';
    END IF;
    IF NOT miau_health_private.valid_envelope(envelope) THEN
      RAISE EXCEPTION 'invalid envelope' USING ERRCODE='22023';
    END IF;
    UPDATE miau_health_private.state SET revision=revision+1,deleted=false,deleted_at=NULL,payload=envelope WHERE user_id=u;
  END IF;
  RETURN jsonb_build_object('revision',st.revision+1);
END $$;

REVOKE ALL ON ALL FUNCTIONS IN SCHEMA miau_health_private
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION miau_health_private.enroll(uuid,uuid,uuid,text,integer) TO miau_health_gateway;
GRANT EXECUTE ON FUNCTION miau_health_private.operate(uuid,uuid,uuid,text,text,bigint,jsonb) TO miau_health_gateway;
GRANT EXECUTE ON FUNCTION miau_health_private.revoke_account(uuid,uuid) TO miau_health_gateway;
COMMIT;
