# Conta Miau unificada — Miau Remédios

Referências: [PR #107 (OTP)](https://github.com/claralimasilva/Miauboxd/pull/107), [PR #109 (OAuth)](https://github.com/claralimasilva/Miauboxd/pull/109) e branch [feat/batch-52-oauth](https://github.com/claralimasilva/Miauboxd/tree/feat/batch-52-oauth).

## Implementação e limites

- Mantém o projeto miau-apps, a sessão segura existente e o UUID do Supabase. O cliente OAuth público usa o mesmo portal, autorização PKCE S256, state aleatório, validade de dez minutos, callback HTTPS exclusivo, UserInfo e refresh OAuth.
- O cliente Android do Miauboxd não deve ser reutilizado. O ID de Remédios deve ser registrado no mesmo projeto. Não incluir client secret, service role nem chave privada.
- A confirmação por código existente ganhou cooldown local de 60 segundos, persistido em armazenamento seguro, verificação do e-mail da resposta e autofill numérico. A confirmação por link continua compatível. A recuperação existente continua condicionada ao template Reset password com {{ .Token }} (flag MIAU_PASSWORD_RECOVERY_CODE).
- O Welcome reutiliza o gatinho e os temas atuais, com acesso opcional à conta. Entrar ou sair não altera medicamentos, lembretes ou backup remoto. A sessão deste app é removida localmente no logout.
- Não habilitar o transporte de saúde em produção por este PR. O gateway, consentimento, criptografia, resolução de conflitos e migração de backups legados ficam preservados; sessões OAuth não são aceitas pelo gateway até que o escopo e a reautenticação sejam validados. Não limpar dados locais sem backup confirmado.
- O repositório é Android e possui dependências nativas (incluindo dart:io); este PR não constitui um port Web/PWA. Não habilitar callback web até existir um port funcional e um cliente próprio.
- Versionamento automático: o workflow automatic-android-release calcula a versão seguinte pela última tag após a aprovação em main. Não criar uma tag manual nesta branch.

## Ativação Android (somente após aceite de segurança)

1. Registrar um cliente OAuth Server público específico do Miau Remédios, no projeto existente, com callback exato https://miau-conta.vercel.app/callback/miau-remedios. Não mudar o cliente do Miauboxd nem o callback do Google.
2. Confirmar rota no portal Vercel, SHA-256 do certificado release e associação Android App Links (assetlinks.json). Testar callback a frio, a quente e cancelamento.
3. Revisar as proteções por client_id do Batch 52 do Miauboxd, verificar usuário tradicional e OAuth, isolamento entre usuários e apps, reautenticação do gateway de saúde e Edge Functions. Não alterar as políticas globais neste PR.
4. Apenas depois, compilar com MIAU_OAUTH_ENABLED=true e MIAU_OAUTH_CLIENT_ID=<id público do Remédios>. A flag está desligada por padrão.
5. Testar cadastro/login Google e e-mail existente com o mesmo UUID, OTP, recuperação, sessão após reinício, revogação e offline; usar contas fictícias e nenhum medicamento real durante a validação.

O botão Google só aparece com configuração válida. Não há criação de projeto, migração de produção ou registro de cliente efetuado por este PR. Testes automáticos simulam o servidor; não substituem teste real de Google, App Links e políticas.
