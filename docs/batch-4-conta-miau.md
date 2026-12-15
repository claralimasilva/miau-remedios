# Batch 4 — Conta Miau e Supabase

Auditoria de 15/12/2026, somente metadados, sem leitura de medicamentos, backups ou usuários reais.

## Resultado confirmado no projeto compartilhado

- `miau-apps`: ACTIVE_HEALTHY, região `sa-east-1` (São Paulo).
- A chave publicável e o endpoint usados pelo app correspondem ao projeto. Não é necessário trocar a chave.
- `public.miau_backups`: RLS ativo; SELECT/INSERT/UPDATE/DELETE para authenticated limitados por auth.uid() = user_id. UPDATE também possui WITH CHECK.
- Chave primária composta (user_id, app_id), FK para auth.users com ON DELETE CASCADE; revisão positiva; payload objeto JSON limitado a 10 MiB; app_id em lista permitida.
- Trigger miau_backup_revision: INSERT fixa revisão 1, UPDATE fixa revisão anterior + 1, atualiza updated_at. Compatível com o CAS esperado desde que o filtro de revisão esteja presente. Teste de concorrência real ainda necessário.
- A função delete-miau-account está ativa com verify_jwt; obtém o usuário pelo token, exige frase e senha, confere a identidade da reautenticação e exclui somente o ID verificado. Não revoga explicitamente todas as sessões antes da exclusão; JWTs já emitidos e corridas precisam de revisão no Batch 5. Não foi chamada.

## Bloqueios

A RLS por usuário não distingue aplicativos logados na mesma conta. O CHECK atual não exige envelope criptografado. Não mudar regras compartilhadas sem planejar compatibilidade com os demais apps. Nenhuma configuração de produção foi alterada.

O conector disponível não lê nem altera os templates de Auth ou Site URL. Confirmar no painel do projeto, Authentication > URL Configuration e Email Templates:

- Site URL: página central da Conta Miau (https://claralimasilva.github.io/miau-conta/), confirmar que está publicada e que indica o resultado corretamente.
- Confirm signup: manter link de confirmação e incluir {{ .Token }} para confirmar por código.
- Reset password: incluir {{ .Token }} para o fluxo de recuperação no aplicativo, preservando compatibilidade com os demais apps.
- Só após confirmar o template, ativar MIAU_PASSWORD_RECOVERY_CODE=true no build ou alterar o default em PR próprio. O padrão continua desligado. Referência: https://supabase.com/docs/guides/auth/auth-email-templates

## Roteiro após merge

Usar conta fictícia: criar/confirmar em um app Miau, entrar no Remédios, fechar/reabrir, conferir estado conectado, sair e entrar novamente; testar rede indisponível e senha incorreta. Quando o template estiver validado, testar código inválido/expirado e troca de senha, entrando também em outro app. Nunca enviar dados reais de saúde no teste. A recuperação só persiste uma sessão após alterar a senha e autenticar novamente.

Backup de saúde permanece desativado em release. O Batch 5 cobre proteção do servidor, isolamento, exclusão/revogação, política de privacidade e aprovação.
