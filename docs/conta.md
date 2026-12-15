# Conta Miau e backup de saúde

> A sincronização de dados de saúde está **desligada em release**
> (`MiauAccount.healthCloudEnabled = false`) até a aprovação da Clara. A
> conta (entrar, criar, sair, excluir) funciona; os botões de backup só
> aparecem em builds de debug com o define descrito em
> [Testar em debug](#testar-em-debug).

## Para quem usa o app

**A conta é opcional.** Medicamentos, histórico, lembretes, moedas e gatos
ficam sempre neste aparelho e funcionam sem internet. A Conta Miau é a
mesma dos outros apps Miau.

Em *Personalizar aplicativo → Conta e backup*:

- **Entrar / Criar conta.** Ao criar, se for preciso confirmar o e-mail,
  o painel mostra "Confirme seu e-mail" com as opções *Digitar código*,
  *Reenviar e-mail* e *Usar outro e-mail*. Também dá para abrir o link do
  e-mail e depois tocar em *Entrar*.
- Conectada, o painel mostra **"Conta Miau conectada como …"**.
- **Esqueci minha senha** (quando liberado): pede o e-mail, envia um
  código, e no mesmo app você digita o código e a nova senha.
- **Privacidade e consentimento**: autorizar ou revogar o backup de saúde.
  Sem autorização, nada é enviado.
- **Chave de recuperação**: gerada no aparelho, diferente da senha.
  Guarde fora do app. Sem ela, outro aparelho não consegue ler o backup.
- **Fazer backup agora**: envia os dados deste aparelho cifrados. Se outro
  aparelho mudou o backup, nada é sobrescrito; use *Sincronizar e revisar*.
- **Sincronizar e revisar**: mostra o que muda neste aparelho e na nuvem
  (medicamentos, doses, estoque, moedas) e, para cada registro alterado
  nos dois lugares, pede que você escolha *Manter deste aparelho* ou
  *Usar da nuvem*. Nada é combinado nem criado automaticamente.
- **Restaurar backup**: mostra antes quantos medicamentos e registros de
  dose seriam adicionados, removidos ou alterados, e avisa se doses
  tomadas sairiam do histórico.
- Depois de restaurar ou de uma sincronização que mudou dados locais, o
  painel pede para conferir e oferece **Recuperar cópia anterior** ou
  **Finalizar**.
- **Sincronização semanal ao abrir o app** (opcional, só depois da
  primeira sincronização manual): só envia quando não há nada a revisar.
  Se houver alterações de outro aparelho ou o backup tiver sido excluído,
  ela não envia nada e o painel avisa.
- **Última sincronização neste aparelho**: data e hora.
- **Excluir backup do Miau Remédios**: apaga só o backup deste app. Os
  dados do aparelho e os backups dos outros apps Miau ficam. Outros
  aparelhos não recriam o backup sem você confirmar.
- **Sair**: encerra a sessão neste aparelho; os dados ficam.
- **Excluir Conta Miau**: exclui a conta e os backups de todos os apps
  Miau (pede a frase EXCLUIR CONTA MIAU e a senha).

## Técnico

### Arquivos

| Arquivo | Papel |
|---|---|
| `lib/miau_http.dart` | Abstração HTTP injetável (`MiauHttp`), implementação real com `HttpClient`, sem redirecionamento, limite de 12 MiB |
| `lib/miau_account.dart` | Autenticação REST no Supabase, sessão, renovação, confirmação, recuperação, portão de saúde |
| `lib/health_consent.dart` | Consentimento versionado e `healthTransferAllowed` |
| `lib/health_vault.dart` | Chave, consentimento, checkpoint, journal e marcadores de revisão, tudo em `flutter_secure_storage` |
| `lib/health_envelope.dart` | AES-256-GCM, AAD = app + versão + user_id |
| `lib/health_cloud_repository.dart` | REST em `public.miau_backups`, revisão otimista, marcador de exclusão |
| `lib/health_sync_coordinator.dart` / `health_sync_plan.dart` / `health_merge.dart` | Mesclagem de três vias e regras de recriação |
| `lib/health_sync_review.dart` | Resumo de alterações, conflitos por item, resolução |
| `lib/health_sync_service.dart` | Fluxos com trava única, journal e checkpoint |
| `lib/health_weekly_sync.dart` | Sincronização semanal silenciosa ao abrir |
| `lib/miau_account_panel.dart`, `lib/health_sync_review_page.dart` | Interface |

### Sessão

- Login: `POST /auth/v1/token?grant_type=password`. A resposta inteira
  (tokens + `user`) fica em `flutter_secure_storage`
  (`miau_remedios_account_v1`). Se não houver `expires_at`, ele é
  calculado a partir de `expires_in`.
- **Renovação proativa**: antes de cada requisição autenticada, se faltar
  menos de 60 s para `expires_at`, chama
  `POST /auth/v1/token?grant_type=refresh_token`.
- **Nova tentativa após 401**: uma única; renova (se outra chamada ainda
  não renovou) e repete. Um segundo 401 é devolvido como falha.
- **Uma renovação por vez**: chamadas concorrentes compartilham o mesmo
  `Future`, porque o refresh token é de uso único no Supabase.
- **Token recusado** (400/401/403) ou resposta com outro `user.id`: apaga
  só a sessão e lança `MiauSessionExpired` ("Sua sessão expirou… os dados
  deste aparelho foram mantidos"). Chave, consentimento, checkpoint e
  dados locais permanecem.
- **Falha de rede/5xx/429**: mantém a sessão e mostra mensagem genérica.
- Sessão corrompida no armazenamento é descartada sem afetar o resto.

### Confirmação de e-mail

- `POST /auth/v1/signup`. Sem `access_token` na resposta, o e-mail fica
  como pendente (`miau_remedios_pending_email_v1`) e o painel mostra o
  estado de confirmação. Login com `email_not_confirmed` também.
- Reenvio: `POST /auth/v1/resend {type: "signup", email}`.
- Código: `POST /auth/v1/verify {type: "email", email, token}` (mesmo
  fluxo do miau-croche, que já confirma por código de seis dígitos).

### Recuperação de senha por código

1. `POST /auth/v1/recover {email}` (resposta igual exista ou não a conta).
2. `POST /auth/v1/verify {type: "recovery", email, token}` → sessão.
3. `PUT /auth/v1/user {password}` com essa sessão.

Depende de o modelo de e-mail **"Reset password"** do projeto
compartilhado conter `{{ .Token }}`. Isso não foi verificado nem
alterado. Por isso o botão fica atrás de
`passwordRecoveryByCodeEnabled = false` em `lib/miau_account.dart`.
Para ligar: confirmar o modelo no painel (Authentication → Email
Templates → Reset Password) e mudar a constante para `true`. Se o modelo
só tiver o link, mudá-lo afeta os outros apps: decisão da Clara.

### Portão de saúde (`healthTransferAllowed`)

Só envia ou lê backup de saúde quando **todos** valem:

1. **Proteções validadas**: `MiauAccount.healthProtectionsValidated` =
   `healthCloudEnabled || (define de debug && kDebugMode && !kReleaseMode && !kProfileMode)`.
2. **Chave desbloqueada** neste aparelho.
3. **Consentimento** desta mesma conta, na versão vigente
   (`HealthConsent.currentPolicyVersion`), não revogado.

A verificação se repete antes de cada requisição ao backup. Os testes
cobrem as 32 combinações dos sinalizadores de build e documentam que
release e profile continuam bloqueados mesmo com o define.

### Testar em debug

```sh
flutter run --debug --dart-define=MIAU_HEALTH_CLOUD_DEBUG=true
```

Em release ou profile o define é ignorado. Use apenas contas fictícias
criadas no painel com *Auto Confirm User* (ver
[`supabase-teste-isolamento.md`](supabase-teste-isolamento.md)): o
cadastro pelo app envia e-mail pelo SMTP compartilhado.

Observação: o gancho do `main.dart` que roda a sincronização semanal ao
abrir ainda checa só `healthCloudEnabled`; para exercitá-la em debug ele
precisa chamar `runWeeklyHealthSyncOnOpen` (ver relatório da etapa 5).

### Criptografia

- AES-256-GCM (`cryptography`), nonce aleatório de 12 bytes por envelope,
  AAD = `["miau-remedios", 1, user_id]`: um envelope não abre em outra
  conta nem em outro app.
- Chave aleatória por conta, gerada no aparelho, guardada só em
  `flutter_secure_storage` e na chave de recuperação mostrada ao usuário.
  Nunca vai ao servidor. Independe da senha: trocar a senha não afeta o
  backup; perder a chave torna o backup ilegível.
- O conteúdo cifrado inclui a revisão; a leitura recusa revisão diferente
  da linha (impede reaproveitar envelope antigo).
- Checkpoint e journal locais também são cifrados com a mesma chave.

### Sincronização

- **Backup** (`synchronize`): mesclagem de três vias entre o checkpoint
  (base), os dados locais e a nuvem; só envia se o resultado for igual
  aos dados locais. Qualquer mudança remota ou conflito → nada é enviado.
- **Sincronizar e revisar** (`prepareReview` → tela → `commitReview`):
  1. compara sem alterar nada;
  2. a tela mostra resumo e conflitos; cada conflito exige escolha;
  3. grava na nuvem com `PATCH ... revision=eq.<esperada>` (CAS);
  4. só então, se o resultado difere dos dados locais, grava o journal
     cifrado com a cópia anterior e aplica via `restoreBackupData(...,
     requireAlarmSuccess: true)`, que reconcilia os alarmes depois de
     gravar;
  5. confere o resultado e só então avança o checkpoint.
- **Conflitos**: medicamentos e doses por registro; preferências (moedas,
  itens, gatos, perfil, tema) como uma unidade. Dose com status `taken` em
  qualquer lado e diferente gera conflito sempre. Estoque está dentro do
  medicamento: edição nos dois lados vira conflito. Nunca se cria dose.
- **Ausência não é exclusão**: um registro só vira tombstone se existia no
  checkpoint.
- **Sem duplicatas**: chave `user_id`/`app_id`; criação usa `POST` (409 se
  já existe); atualização sempre condicionada à revisão.
- **Sem execuções concorrentes**: trava por conta em
  `HealthSyncService` (`HealthSyncBusy`), além do `busy` do painel.
- **Aparelho novo** (sem checkpoint, com backup remoto): exige
  *Restaurar backup* com prévia; não mescla automaticamente.

### Falhas e dados locais

| Momento da falha | Dados locais | Nuvem | Checkpoint | Journal |
|---|---|---|---|---|
| Antes de gravar na nuvem (rede, conflito, 409) | intactos | inalterada | inalterado | não criado |
| Dado local mudou durante a revisão | intactos | inalterada | inalterado | não criado |
| Gravação local falhou depois da nuvem | intactos (o store reverte) | nova revisão | inalterado | mantido |
| App fechado no meio da aplicação local | journal permite voltar | nova revisão | inalterado | mantido |

Com journal pendente, novas operações são recusadas até *Recuperar cópia
anterior* ou *Finalizar*. A base antiga continua válida para a próxima
mesclagem.

### Exclusão do backup só deste app

- Lê a linha (`user_id = eu`, `app_id = 'miau-remedios'`), confirma com o
  usuário e faz `PATCH ... revision=eq.N` gravando, na revisão N+1, um
  **marcador cifrado** `{revision, deleted: true, deletedAt}` no lugar do
  payload. Nenhum dado de saúde fica no servidor.
- A linha não é apagada fisicamente para que a revisão nunca recomece:
  qualquer aparelho com base ≤ N vê uma exclusão mais nova e recusa enviar
  (`HealthCloudBackupDeleted`); a semanal só marca "revisar".
- Recriar exige confirmação explícita e continua a sequência (N+2).
- Se a linha sumir por fora (ex.: apagada no painel ou por outro app), um
  aparelho com checkpoint também recusa enviar
  (`HealthCloudBackupMissing`) até o usuário confirmar um backup novo.
- Ao excluir: sincronização semanal desativada e consentimento revogado
  neste aparelho; checkpoint mantido.
- **Limite do lado do cliente**: o servidor (RLS só por `user_id`) não
  impede que um cliente com a sessão apague ou sobrescreva a linha. Uma
  garantia no servidor exigiria política/gatilho específico para
  `app_id = 'miau-remedios'` (ex.: proibir `DELETE` e exigir revisão
  crescente). Não foi feito: afeta tabela compartilhada.

### Offline

Nenhuma tela, lembrete ou widget depende da conta. A semanal roda em
segundo plano ao abrir, nunca lança erro e registra só "Sincronização
semanal não concluída." no log de debug.

### Logs

Somente mensagens genéricas em português. Nunca são registrados e-mails,
tokens, payloads, dados de saúde ou exceções brutas; as mensagens de erro
mostradas ao usuário são fixas (`MiauAuthFailure.message`).

### Testes

- `test/miau_account_session_test.dart`: sessão, renovação proativa,
  401 + nova tentativa, renovação compartilhada, token recusado,
  falha de rede, confirmação, recuperação, transporte do backup.
- `test/health_consent_test.dart`: todas as combinações do portão.
- `test/health_sync_flow_test.dart`: dois aparelhos fictícios contra um
  servidor falso com semântica de RLS/PostgREST: primeiro backup,
  aparelho novo, mesclagem, conflitos por item, dose tomada, moedas,
  falhas, trava única, exclusão com marcador, semanal.
- `test/miau_account_panel_test.dart`: interface.
