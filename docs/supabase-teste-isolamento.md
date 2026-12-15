# Teste de isolamento entre duas contas fictícias

> **Status: NÃO EXECUTADO.** O agente não fez nenhuma chamada ao projeto
> Supabase real (o sistema de autenticação e e-mail é compartilhado com
> miauboxd, miau-croche, miau-treino e miau-conta). Este roteiro é para a
> Clara executar. Os testes automatizados do app usam um servidor falso em
> memória (`test/support/fake_cloud.dart`) que imita RLS por `user_id`.

Projeto: "miau-apps" (`gpdlrimrskohvgcanuod`), tabela `public.miau_backups`.

## 0. Antes de começar

1. Rode a **Parte A** de [`supabase-rls-checks.sql`](supabase-rls-checks.sql)
   e anote: RLS ligado, políticas por comando, chave primária, FK com
   cascade, gatilhos de `revision`.
2. Rode a **Parte B** (simulação com `set local role`, só leitura).
3. Só então siga o teste ponta a ponta abaixo.

## 1. Criar duas contas fictícias sem disparar e-mail

Use o painel, não o cadastro do app (o cadastro envia e-mail pelo SMTP
compartilhado e e-mails fictícios voltam como rejeição):

1. *Authentication → Users → Add user → Create new user*.
2. Conta A: `miau-teste-a@example.invalid`, senha forte aleatória,
   marcar **Auto Confirm User**.
3. Conta B: `miau-teste-b@example.invalid`, idem.
4. Anote os dois UUIDs (A e B).

## 2. Obter tokens (terminal, sem guardar em arquivo)

```sh
URL=https://gpdlrimrskohvgcanuod.supabase.co
KEY=sb_publishable_s_rss8MaInl5RhnhbaltRQ_ey0oqBMM   # chave publicável
# Conta A
curl -s "$URL/auth/v1/token?grant_type=password" -H "apikey: $KEY" \
  -H 'Content-Type: application/json' \
  -d '{"email":"miau-teste-a@example.invalid","password":"<senha A>"}' | jq -r .access_token
```

Guarde em variáveis do shell (`TA`, `TB`); não cole tokens em issues ou
logs. Repita para a conta B.

## 3. Conta A cria uma linha de teste (sem dados de saúde)

```sh
curl -s "$URL/rest/v1/miau_backups" -H "apikey: $KEY" -H "Authorization: Bearer $TA" \
  -H 'Content-Type: application/json' -H 'Prefer: return=representation' \
  -d '{"user_id":"<UUID A>","app_id":"miau-remedios","revision":1,"payload":{"teste":"isolamento"}}'
```

Esperado: 201 com a linha. (Se houver validação de envelope no servidor,
um 400/403 aqui também é aceitável: anote.)

## 4. Conta B tenta acessar a linha de A

| # | Requisição (com `Authorization: Bearer $TB`) | Esperado |
|---|---|---|
| 4.1 | `GET /rest/v1/miau_backups?user_id=eq.<UUID A>` | `[]` |
| 4.2 | `GET /rest/v1/miau_backups?app_id=eq.miau-remedios` | `[]` (só linhas de B) |
| 4.3 | `PATCH /rest/v1/miau_backups?user_id=eq.<UUID A>&app_id=eq.miau-remedios` com `{"revision":2}` e `Prefer: return=representation` | `[]` |
| 4.4 | `DELETE /rest/v1/miau_backups?user_id=eq.<UUID A>&app_id=eq.miau-remedios` com `Prefer: return=representation` | `[]` |
| 4.5 | `POST /rest/v1/miau_backups` com `user_id` = A | 401/403 (`42501`, RLS) |
| 4.6 | `GET` sem `Authorization` (só `apikey`) | `[]` ou 401 |

Depois, confirme como A (`GET ...?user_id=eq.<UUID A>`) que a linha
continua com `revision = 1`.

## 5. Revisão e conflito (opcional)

Como A: `PATCH ...&revision=eq.1` com `{"revision":2,...}` → 1 linha.
Repita o mesmo `PATCH ...&revision=eq.1` → `[]` (a revisão antiga não
sobrescreve). É o mecanismo que o app usa para não perder dados de outro
aparelho.

## 6. Limpeza

1. Como A: `DELETE /rest/v1/miau_backups?user_id=eq.<UUID A>&app_id=eq.miau-remedios`.
2. No painel, apagar as contas A e B (o cascade remove o que sobrar).
3. Rode a consulta A7 do SQL e confira que nada fictício ficou.

## Resultado

| Passo | Resultado | Data | Observações |
|---|---|---|---|
| A (catálogo) | não executado | | |
| B (simulação) | não executado | | |
| 3–5 (REST) | não executado | | |
