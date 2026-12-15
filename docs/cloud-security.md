# Conta Miau — proteção de dados de saúde

Status (etapa 5): conta com renovação de sessão, confirmação de e-mail e recuperação por código (atrás de flag). Transporte de saúde implementado e **bloqueado em release** (`healthCloudEnabled = false`); só abre em build de debug com `--dart-define=MIAU_HEALTH_CLOUD_DEBUG=true`. Não publicar sincronização até concluir os critérios abaixo. Detalhes em [`conta.md`](conta.md).

## Auditoria

O armazenamento atual usa SharedPreferences e integrações nativas de widget. O backup local JSON v1 inclui medicamentos, histórico, perfil, tema, moedas, itens e skins. Não há cliente de nuvem no código principal anterior. O backup não representa todos os alarmes adiados do Android, nem há garantia transacional entre preferências e alarmes.

O PR Miauboxd #96 usa REST, sessão segura, revisão otimista e mesclagem por base comum. O projeto compartilhado tem RLS por usuário, chave composta user_id/app_id, limite de 10 MiB e exclusão em cascata do usuário. RLS não é isolamento entre aplicativos do mesmo usuário nem criptografia ponta a ponta.

## Critérios obrigatórios antes de liberar

- Consentimento destacado, específico, versionado, revogável, independente do login; política de privacidade e avaliação de impacto LGPD (arts. 5, 11, 18, 46). Definir retenção, contato do controlador, exportação e exclusão.
- Usar AEAD de biblioteca auditada (AES-256-GCM ou XChaCha20-Poly1305), nonce exclusivo, chave aleatória por conta e recuperação independente da senha de login. Vincular envelope ao usuário, app e versão; impedir replay e substituição. Não guardar chave ou base de mesclagem em preferências abertas. Testar perda de dispositivo, troca de senha e recuperação.
- Validar envelope cifrado no servidor, bloquear escrita em texto claro e impedir acesso cruzado entre apps conforme modelo de ameaça. Fazer testes de RLS com contas fictícias; não ler dados reais. Não alterar políticas de outros apps sem revisão.
- Migrar com cópia local preservada, versão de esquema e validação integral antes de aplicar. Inventariar armazenamento nativo e Flutter, incluindo adiamentos. Não importar dados de outra conta automaticamente.
- Identidade imutável de ocorrência de dose independente de horário editável; migração determinística de IDs legados e resolução de colisões. Mesclagem de três vias com tombstones persistentes, revisão CAS e bloqueio de conflitos de histórico tomado, estoque e moedas. Não inferir uma nova tomada.
- Aplicação transacional com journal de recuperação, coordenação com widget e ações em background. Reconciliação idempotente de alarmes após commit; evitar cancelAll antes de validação e preservar alarmes válidos se o agendamento falhar. Testar reinício, falta de internet, permissão negada, +1h/+6h e snooze.
- Backup manual e automático somente após consentimento e desbloqueio da chave. Exclusão exclusiva com app_id e user_id e revisão, revogação e proteção contra recriação por dispositivos antigos.
- Verificar revogação de sessões e escopo da função delete-miau-account. O endpoint existente verifica senha e identidade e exclui a conta inteira; o FK remove backups. Não chamar com conta real em testes.
- Testes Flutter e Android físicos, CI, revisão independente de segurança e privacidade. Nenhum release automático desta funcionalidade antes da aprovação.

## Situação dos critérios (14/12/2026)

Legenda: **feito** = implementado e coberto por teste automatizado;
**parcial** = falta parte ou validação fora do código; **pendente** =
depende da Clara ou de revisão externa.

| Critério | Situação | Observação |
|---|---|---|
| Consentimento destacado, específico, versionado, revogável, independente do login | feito | `HealthConsent` + painel; `healthTransferAllowed` exige versão vigente e mesma conta |
| Política de privacidade e avaliação LGPD | pendente | Rascunho em [`privacidade-rascunho.md`](privacidade-rascunho.md); precisa de revisão e dados reais |
| Retenção, contato do controlador | pendente | Campos em aberto no rascunho |
| Exportação e exclusão | parcial | Exportação JSON/PDF local existente; exclusão do backup só deste app (marcador) e da conta; sem exportação do backup remoto (é o mesmo conteúdo local) |
| AEAD auditada, nonce exclusivo, chave aleatória por conta, recuperação independente da senha | feito | AES-256-GCM (`cryptography`), nonce aleatório de 12 bytes |
| Envelope vinculado a usuário, app e versão; anti-replay/substituição | feito | AAD com app/versão/user_id; revisão dentro do envelope conferida na leitura |
| Chave e base fora de preferências abertas | feito | `flutter_secure_storage`; checkpoint e journal cifrados |
| Testar perda de dispositivo, troca de senha e recuperação | parcial | Recuperação de senha testada com HTTP falso; chave independe da senha; perda de aparelho só documentada |
| Validar envelope no servidor, bloquear texto claro | pendente | Exige mudança no servidor compartilhado; consultas em [`supabase-rls-checks.sql`](supabase-rls-checks.sql) mostram se há CHECK |
| Impedir acesso cruzado entre apps | pendente | RLS é por `user_id`; outro app Miau com a sessão poderia apagar/sobrescrever (não ler) a linha |
| Testes de RLS com contas fictícias | pendente | SQL e roteiro prontos, **não executados** ([`supabase-teste-isolamento.md`](supabase-teste-isolamento.md)); app testado contra servidor falso |
| Migração com cópia local, versão de esquema, validação antes de aplicar | feito | Journal cifrado, `schemaVersion` 1/2 local e 2 na nuvem, validação completa antes de aplicar |
| Não importar dados de outra conta automaticamente | feito | Aparelho novo exige restauração com prévia; AAD impede abrir envelope de outra conta |
| Identidade imutável de ocorrência de dose | parcial | ID = medicamento + data + horário; editar horário muda a identidade (depende da etapa 4) |
| Mesclagem de três vias, tombstones, CAS, conflitos de dose tomada/estoque/moedas bloqueados | feito | Resolução explícita item a item na interface; nunca cria dose |
| Aplicação transacional com journal; reconciliação de alarmes após commit | parcial | Journal e ordem nuvem→local feitos; alarmes reconciliados por `restoreBackupData` (outra etapa); widget e ações em background não coordenados |
| Testar reinício, falta de internet, permissão negada, snooze | parcial | Falta de internet e falhas em cada fase testadas; o resto exige aparelho físico |
| Backup manual e automático só após consentimento e chave | feito | Portão antes de cada requisição; semanal só após a primeira sincronização manual |
| Exclusão só com app_id + user_id + revisão; proteção contra recriação | feito (cliente) | Marcador cifrado na revisão seguinte; aparelhos antigos recusam enviar. Garantia no servidor pendente |
| Revogação de sessões e escopo de delete-miau-account | parcial | Token recusado encerra a sessão local; função não chamada em testes |
| Renovação de sessão | feito | Proativa antes de `expires_at`, nova tentativa após 401, refresh compartilhado |
| Testes físicos Android, revisão independente | pendente | — |
| Nenhum release automático antes da aprovação | feito | `healthCloudEnabled = false`; define só em debug; teste documenta |

Não registrar dados de saúde, tokens, payloads ou exceções brutas. A notificação local pode conter dados visíveis ao usuário; revisar tela bloqueada, widgets e backup Android.
