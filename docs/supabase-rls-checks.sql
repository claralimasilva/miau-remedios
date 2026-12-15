-- =====================================================================
-- Miau Remédios: verificação de RLS em public.miau_backups
-- Projeto Supabase "miau-apps" (gpdlrimrskohvgcanuod)
--
-- NÃO EXECUTADO pelo agente. Para colar no SQL Editor do painel.
-- Parte A: somente leitura (catálogo do Postgres e contagens agregadas).
-- Parte B: simulação de usuários com SET LOCAL ROLE dentro de transação
--          sempre terminada em ROLLBACK; não grava nada.
-- Parte C (opcional): tentativas de escrita indevida, também com ROLLBACK.
--
-- Nenhuma consulta lê o conteúdo de payload. UUIDs abaixo são fictícios.
--   Conta A: 00000000-0000-4000-8000-00000000000a
--   Conta B: 00000000-0000-4000-8000-00000000000b
-- =====================================================================


-- ---------------------------------------------------------------------
-- A1. RLS ligado na tabela? Esperado: rls_enabled = true.
--     rls_forced = true também impede bypass pelo dono da tabela
--     (opcional; o service role sempre ignora RLS).
-- ---------------------------------------------------------------------
select c.relname          as tabela,
       c.relrowsecurity   as rls_enabled,
       c.relforcerowsecurity as rls_forced
from pg_class c
join pg_namespace n on n.oid = c.relnamespace
where n.nspname = 'public' and c.relname = 'miau_backups';


-- ---------------------------------------------------------------------
-- A2. Políticas existentes. Conferir para cada comando (SELECT, INSERT,
--     UPDATE, DELETE, ALL):
--     - roles inclui só authenticated (não anon/public);
--     - qual / with_check exigem user_id = auth.uid()  (ou (select auth.uid()));
--     - UPDATE tem with_check (impede trocar user_id para outra conta);
--     - se app_id aparece na condição (isolamento entre aplicativos).
-- ---------------------------------------------------------------------
select policyname,
       permissive,
       roles,
       cmd,
       qual        as using_expr,
       with_check  as with_check_expr
from pg_policies
where schemaname = 'public' and tablename = 'miau_backups'
order by cmd, policyname;


-- ---------------------------------------------------------------------
-- A3. Colunas, tipos e padrões. O cliente usa:
--     user_id, app_id, revision, payload, updated_at.
-- ---------------------------------------------------------------------
select column_name, data_type, is_nullable, column_default
from information_schema.columns
where table_schema = 'public' and table_name = 'miau_backups'
order by ordinal_position;


-- ---------------------------------------------------------------------
-- A4. Restrições: chave primária (esperado: user_id, app_id), FK para
--     auth.users com ON DELETE CASCADE, CHECK de tamanho (10 MiB).
--     Anotar se existe CHECK sobre o formato do payload (envelope cifrado).
-- ---------------------------------------------------------------------
select conname,
       contype,
       pg_get_constraintdef(oid) as definicao
from pg_constraint
where conrelid = 'public.miau_backups'::regclass
order by contype, conname;


-- ---------------------------------------------------------------------
-- A5. Gatilhos (ex.: incremento de revision, updated_at, validação).
--     IMPORTANTE para o Miau Remédios: o cliente envia revision =
--     revisão esperada + 1 e confere o valor devolvido. Se um gatilho
--     define revision sozinho, ele precisa produzir exatamente esse valor.
-- ---------------------------------------------------------------------
select tgname,
       tgenabled,
       pg_get_triggerdef(oid) as definicao
from pg_trigger
where tgrelid = 'public.miau_backups'::regclass and not tgisinternal
order by tgname;

-- Corpo das funções usadas pelos gatilhos (somente leitura).
select p.proname, pg_get_functiondef(p.oid) as definicao
from pg_trigger t
join pg_proc p on p.oid = t.tgfoid
where t.tgrelid = 'public.miau_backups'::regclass and not t.tgisinternal;


-- ---------------------------------------------------------------------
-- A6. Privilégios de tabela. Esperado: anon sem privilégios (ou, se
--     houver, RLS sem política para anon). authenticated com
--     SELECT/INSERT/UPDATE/DELETE limitado por RLS.
-- ---------------------------------------------------------------------
select grantee, privilege_type
from information_schema.role_table_grants
where table_schema = 'public' and table_name = 'miau_backups'
order by grantee, privilege_type;


-- ---------------------------------------------------------------------
-- A7. Visão agregada por aplicativo (sem user_id, sem payload).
--     Útil para ver se app_id = 'miau-remedios' já existe.
-- ---------------------------------------------------------------------
select app_id, count(*) as linhas, max(revision) as maior_revisao
from public.miau_backups
group by app_id
order by app_id;


-- =====================================================================
-- PARTE B. Simulação de dois usuários fictícios (somente leitura).
-- Cada bloco abre uma transação, assume o papel authenticated com um
-- JWT simulado e termina em ROLLBACK. Rode um bloco por vez.
-- =====================================================================

-- B1. Como conta A: auth.uid() deve ser A; nenhuma linha de outra conta
--     pode ser visível. Esperado: uid = A, linhas_de_outras_contas = 0.
begin;
set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-00000000000a","role":"authenticated"}', true);
select auth.uid() as uid;
select count(*) as linhas_de_outras_contas
from public.miau_backups
where user_id <> '00000000-0000-4000-8000-00000000000a'::uuid;
select count(*) as linhas_da_conta_b
from public.miau_backups
where user_id = '00000000-0000-4000-8000-00000000000b'::uuid;
rollback;

-- B2. Como conta B: o mesmo, invertido. Esperado: 0 e 0.
begin;
set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-00000000000b","role":"authenticated"}', true);
select auth.uid() as uid;
select count(*) as linhas_de_outras_contas
from public.miau_backups
where user_id <> '00000000-0000-4000-8000-00000000000b'::uuid;
rollback;

-- B3. Como anon (sem login). Esperado: 0 linhas ou erro de permissão.
begin;
set local role anon;
select set_config('request.jwt.claims', '{"role":"anon"}', true);
select count(*) as linhas_visiveis_para_anon from public.miau_backups;
rollback;


-- =====================================================================
-- PARTE C (OPCIONAL). Tentativas de escrita indevida, todas revertidas.
-- Cada comando deve FALHAR com "new row violates row-level security
-- policy" (INSERT/UPDATE) ou afetar 0 linhas (UPDATE/DELETE em linhas de
-- outra conta). Se algum afetar linhas, o ROLLBACK desfaz e o resultado
-- indica falha de isolamento: me avise antes de qualquer correção.
-- Rode cada bloco separadamente (um erro aborta a transação).
-- =====================================================================

-- C1. A tenta criar linha em nome de B. Esperado: erro de RLS.
--     Se o erro for de chave estrangeira (B não existe em auth.users) ou
--     de CHECK em vez de RLS, a política NÃO bloqueou: falha de isolamento.
begin;
set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-00000000000a","role":"authenticated"}', true);
insert into public.miau_backups (user_id, app_id, revision, payload)
values ('00000000-0000-4000-8000-00000000000b', 'miau-remedios', 1,
        '{"teste":"isolamento"}'::jsonb);
rollback;

-- C2. A tenta alterar e apagar linhas de qualquer outra conta.
--     Esperado: UPDATE 0 e DELETE 0.
begin;
set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-00000000000a","role":"authenticated"}', true);
update public.miau_backups set revision = revision
where user_id <> '00000000-0000-4000-8000-00000000000a'::uuid;
delete from public.miau_backups
where user_id <> '00000000-0000-4000-8000-00000000000a'::uuid;
rollback;


-- =====================================================================
-- Considerações entre aplicativos (ler, não executar)
-- - Se as políticas filtram só user_id, qualquer app Miau com a sessão do
--   usuário pode ler/alterar a linha app_id = 'miau-remedios' do mesmo
--   usuário. O Miau Remédios mitiga com criptografia no aparelho (o
--   payload é um envelope AES-256-GCM com chave que nunca sai do aparelho
--   ou da chave de recuperação), mas outro app ainda poderia apagar ou
--   sobrescrever a linha. Isolamento real entre apps exigiria mudança de
--   política (decisão sua, afeta os outros apps).
-- - O Miau Remédios nunca apaga fisicamente a própria linha ao excluir o
--   backup: grava um marcador cifrado na revisão seguinte. Uma política
--   que bloqueasse DELETE para app_id = 'miau-remedios' seria compatível,
--   mas também impediria limpeza manual; não aplicar sem revisão.
-- - Exclusão da conta (função delete-miau-account) remove as linhas de
--   todos os apps via ON DELETE CASCADE (confirmar em A4).
-- =====================================================================
