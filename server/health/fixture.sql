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
CREATE TABLE public.miau_backups(user_id uuid, app_id text, payload jsonb);
INSERT INTO public.miau_backups VALUES('00000000-0000-4000-8000-00000000000a','miau-treino','{"fixture":true}');
