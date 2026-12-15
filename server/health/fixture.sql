-- Disposable database only. Simulates the minimum Supabase Auth schema.
CREATE ROLE anon NOLOGIN;
CREATE ROLE authenticated NOLOGIN;
CREATE ROLE service_role NOLOGIN BYPASSRLS;
CREATE SCHEMA auth;
CREATE TABLE auth.users(id uuid PRIMARY KEY);
CREATE TABLE auth.sessions(id uuid PRIMARY KEY, user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE, not_after timestamptz);
INSERT INTO auth.users VALUES ('00000000-0000-4000-8000-00000000000a'),('00000000-0000-4000-8000-00000000000b');
INSERT INTO auth.sessions VALUES
('10000000-0000-4000-8000-00000000000a','00000000-0000-4000-8000-00000000000a',NULL),
('10000000-0000-4000-8000-00000000000b','00000000-0000-4000-8000-00000000000b',NULL),
('20000000-0000-4000-8000-00000000000a','00000000-0000-4000-8000-00000000000a',now()-interval '1 day');
-- Sentinel unrelated app data; candidate must never modify it.
CREATE TABLE public.miau_backups(user_id uuid NOT NULL, app_id text NOT NULL, payload jsonb NOT NULL, revision bigint NOT NULL DEFAULT 1, PRIMARY KEY(user_id,app_id));
INSERT INTO public.miau_backups(user_id,app_id,payload) VALUES('00000000-0000-4000-8000-00000000000a','miau-treino','{"fixture":true}');

-- Model the existing four owner policies, with synthetic identity only.
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $fn$
  SELECT nullif(current_setting('request.jwt.claim.sub',true),'')::uuid
$fn$;
GRANT USAGE ON SCHEMA auth TO authenticated;
GRANT EXECUTE ON FUNCTION auth.uid() TO authenticated;
ALTER TABLE public.miau_backups ENABLE ROW LEVEL SECURITY;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.miau_backups TO authenticated;
CREATE POLICY miau_backup_select ON public.miau_backups FOR SELECT TO authenticated USING ((SELECT auth.uid())=user_id);
CREATE POLICY miau_backup_insert ON public.miau_backups FOR INSERT TO authenticated WITH CHECK ((SELECT auth.uid())=user_id);
CREATE POLICY miau_backup_update ON public.miau_backups FOR UPDATE TO authenticated USING ((SELECT auth.uid())=user_id) WITH CHECK ((SELECT auth.uid())=user_id);
CREATE POLICY miau_backup_delete ON public.miau_backups FOR DELETE TO authenticated USING ((SELECT auth.uid())=user_id);
