# Conta Miau — proteção de dados de saúde

Status: autenticação experimental; transporte de dados de saúde ausente e bloqueado. Não publicar sincronização até concluir os critérios abaixo.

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

Não registrar dados de saúde, tokens, payloads ou exceções brutas. A notificação local pode conter dados visíveis ao usuário; revisar tela bloqueada, widgets e backup Android.
