-- Laboratório descartável: somente dados sintéticos, nenhuma tabela real.
-- Execute em PostgreSQL de teste. Valida apenas formato, não autenticação AES.
BEGIN;
CREATE TEMP TABLE batch5_envelopes (
  payload jsonb NOT NULL,
  CHECK (
    jsonb_typeof(payload) = 'object'
    AND payload ?& ARRAY['version','algorithm','nonce','ciphertext','tag']
    AND (payload - ARRAY['version','algorithm','nonce','ciphertext','tag']) = '{}'::jsonb
    AND payload->'version' = '1'::jsonb
    AND payload->>'algorithm' = 'AES-256-GCM'
    AND jsonb_typeof(payload->'nonce') = 'string'
    AND jsonb_typeof(payload->'tag') = 'string'
    AND jsonb_typeof(payload->'ciphertext') = 'string'
    AND CASE WHEN length(payload->>'nonce') = 16
      AND (payload->>'nonce') ~ '^[A-Za-z0-9+/]{16}$'
      AND length(payload->>'tag') = 24
      AND (payload->>'tag') ~ '^[A-Za-z0-9+/]{22}==$'
      AND length(payload->>'ciphertext') BETWEEN 4 AND 9786712
      AND (payload->>'ciphertext') ~ '^[A-Za-z0-9+/]+={0,2}$'
      AND length(payload->>'ciphertext') % 4 = 0
      THEN octet_length(decode(payload->>'nonce', 'base64')) = 12
       AND octet_length(decode(payload->>'tag', 'base64')) = 16
       AND octet_length(decode(payload->>'ciphertext', 'base64')) <= 7340032
      ELSE false END
  )
);
DO $$
DECLARE
  good jsonb := '{"version":1,"algorithm":"AES-256-GCM","nonce":"AAAAAAAAAAAAAAAA","tag":"AAAAAAAAAAAAAAAAAAAAAA==","ciphertext":"YWJj"}';
  bad jsonb;
BEGIN
  INSERT INTO batch5_envelopes VALUES (good);
  FOR bad IN SELECT value FROM jsonb_array_elements(jsonb_build_array(
    '{"medicamentos":[]}'::jsonb,
    good - 'tag',
    good || '{"extra":"texto"}'::jsonb,
    good || '{"algorithm":"none"}'::jsonb,
    good || '{"nonce":"AAAA"}'::jsonb,
    good || '{"tag":null}'::jsonb,
    good || '{"ciphertext":"%%%!"}'::jsonb,
    good || '{"version":2}'::jsonb
  )) LOOP
    BEGIN
      INSERT INTO batch5_envelopes VALUES (bad);
      RAISE EXCEPTION 'Envelope inválido aceito';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
  END LOOP;
END $$;
ROLLBACK;
