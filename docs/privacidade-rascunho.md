# RASCUNHO: Política de privacidade e avaliação LGPD do Miau Remédios

> **RASCUNHO, NÃO PUBLICAR.** Escrito pelo agente para revisão da Clara.
> Não é aconselhamento jurídico. Itens entre `[colchetes]` precisam de
> decisão ou dado real. Recomenda-se revisão por pessoa com conhecimento
> de LGPD antes de liberar a sincronização (`healthCloudEnabled`).

---

## Parte 1. Política de privacidade (texto para o usuário)

**Última atualização:** `[data]` · **Versão da política:** 1
(corresponde a `HealthConsent.currentPolicyVersion = 1`; mudar a versão
exige novo consentimento no app).

### Quem é a controladora

`[Nome completo ou razão social]`, `[CPF/CNPJ, se aplicável]`.
Contato para privacidade: `[e-mail dedicado, ex.: privacidade@...]`.
Encarregada (DPO): `[nome ou "a própria controladora", conforme
Resolução CD/ANPD nº 2/2022 para agentes de pequeno porte]`.

### O que o app faz sem conta

O Miau Remédios funciona inteiro neste aparelho. Medicamentos, horários,
histórico de doses, estoque, moedas, gatos e preferências ficam só no
aparelho. Nada disso é enviado sem a sua ação.

### Conta Miau (opcional)

Se você criar uma Conta Miau, tratamos seu **e-mail**, a **senha** (guardada
pelo provedor de autenticação apenas como hash) e dados técnicos da sessão.
A conta é a mesma dos outros apps Miau. Finalidade: identificar você e
permitir backup. Base legal: execução de contrato/procedimentos
preliminares (art. 7º, V).

### Backup e sincronização de saúde (opcional, com consentimento)

Se você **autorizar expressamente** no app, o backup pode incluir:
medicamentos, doses e horários, histórico de doses (tomadas, puladas),
estoque, observações, moedas, itens e preferências. São **dados pessoais
sensíveis referentes à saúde** (art. 5º, II).

- **Finalidade:** guardar uma cópia para recuperar e sincronizar entre
  seus aparelhos. Não usamos para nenhuma outra finalidade, não vendemos,
  não usamos para publicidade nem para perfis.
- **Base legal:** consentimento específico e destacado (art. 11, I).
- **Como protegemos:** os dados são **cifrados no seu aparelho**
  (AES-256-GCM) antes do envio, com uma chave que só você tem (chave de
  recuperação). O servidor guarda apenas o conteúdo cifrado, seu
  identificador de conta, a revisão, datas de consentimento/exclusão e
  metadados de autorização de dispositivos (hash da credencial, não a
  credencial em texto claro). Não recebemos a chave de recuperação e,
  portanto, não temos meios de decifrar o conteúdo com os dados armazenados.
- **Sem a chave de recuperação**, o backup não pode ser lido por ninguém,
  inclusive por você em outro aparelho.
- **Revogar (proposta para a versão futura):** a autorização local pode
  ser retirada a qualquer momento, suspendendo os envios neste aparelho.
  A revogação global, confirmada com a senha, remove o conteúdo do backup
  remoto e as autorizações de todos os aparelhos, mantendo apenas o
  marcador de exclusão e os metadados estritamente necessários. Se não
  houver conexão, a autorização local é retirada, mas a exclusão remota
  só é confirmada após resposta do servidor; a operação pode ser repetida
  de outro aparelho. Os dados locais permanecem. Este comportamento já
  está implementado no modo experimental e depende de aprovação para
  ser disponibilizado ao público.

### Onde os dados ficam

O projeto Supabase está na região São Paulo (sa-east-1), confirmada na
auditoria do Batch 4. A localização do banco não comprova que todo o
tratamento ocorre no Brasil: falta verificar subprocessadores, logs,
suporte, redundância e serviços de e-mail e documentar eventuais
transferências internacionais e respectivos mecanismos legais.

### Retenção

- Dados no aparelho: até você apagar ou desinstalar o app.
- Backup na nuvem: enquanto a conta existir ou até você excluir o backup.
  Ao excluir o backup do Miau Remédios, o conteúdo cifrado é substituído
  por um marcador de exclusão (sem dados de saúde) que impede que um
  aparelho antigo recrie o backup sem a sua confirmação. O marcador
  permanece até a exclusão da conta. `[Decidir prazo para contas
  inativas, ex.: excluir após N meses sem acesso, com aviso.]`
- Conta: até você excluir. A exclusão da Conta Miau apaga a conta e os
  backups de **todos** os apps Miau. `[Confirmar retenção de logs do
  provedor de autenticação.]`

### Seus direitos (art. 18)

Confirmação e acesso, correção, anonimização/bloqueio/eliminação,
portabilidade, informação sobre compartilhamento, revogação do
consentimento e eliminação dos dados tratados com consentimento.

Como exercer no app:
- **Acesso/portabilidade:** exportação local (JSON/PDF) já existente.
- **Eliminação do backup:** *Excluir backup do Miau Remédios*.
- **Eliminação da conta:** *Excluir Conta Miau*.
- **Revogação:** *Privacidade e consentimento*.
- Outros pedidos: `[e-mail de contato]`, resposta em até `[15]` dias.

### Compartilhamento

Somente com operadores necessários: Supabase (hospedagem e autenticação)
e `[provedor de e-mail SMTP, se houver]`. Nenhum outro.

### Segurança (art. 46)

Criptografia no aparelho, conexão HTTPS, armazenamento seguro do sistema
(Android Keystore) para sessão, chave e credencial do dispositivo. O
servidor experimental usa um esquema privado, uma role exclusiva e
valida conta, sessão e autorização do dispositivo a cada operação. Antes
 da publicação, validar o isolamento, a configuração de logs e o ambiente
 de hospedagem. Não incluir dados de saúde nem credenciais nos logs. Em caso de incidente com risco relevante,
comunicaremos a ANPD e as pessoas afetadas (art. 48).

### Crianças e adolescentes

`[Decidir: idade mínima para criar conta; consentimento de responsável
(art. 14).]`

### Alterações

Mudanças nesta política aumentam a versão; o app pede nova autorização
antes de qualquer envio.

---

## Parte 2. Roteiro de avaliação de impacto (RIPD) — esboço

| Item | Situação atual | Pendência |
|---|---|---|
| **Art. 5º** — classificação | Dados de saúde = sensíveis (II). E-mail = pessoal (I). Backup cifrado continua sendo dado pessoal (é reversível com a chave). | Confirmar se a controladora é pessoa física ou jurídica; agente de pequeno porte? |
| **Art. 6º** — princípios | Finalidade única (backup/sincronização); necessidade (sem telemetria); transparência (tela de consentimento + política); segurança (cifra no aparelho). | Revisar se observações livres dos medicamentos precisam ir no backup. |
| **Art. 7º / 11** — bases | Conta: art. 7º, V. Saúde: art. 11, I (consentimento destacado e específico, separado do login, versionado, revogável). | Texto final da tela de consentimento alinhado a esta política. |
| **Art. 18** — direitos | Exportação local, exclusão do backup, exclusão da conta, revogação no app. | Canal de contato; prazo de resposta; procedimento para pedidos fora do app. |
| **Art. 33** — transferência | Banco na região São Paulo (sa-east-1). | Verificar operações e subprocessadores fora do Brasil; registrar mecanismo aplicável. |
| **Art. 37** — registro | — | Manter registro das operações (este documento + `docs/conta.md`). |
| **Art. 46** — segurança | AES-256-GCM no aparelho; chave fora do servidor; RLS por `user_id`; sessão em armazenamento seguro; renovação de token; sem logs sensíveis. | Validar RLS ([`supabase-rls-checks.sql`](supabase-rls-checks.sql)); RLS não isola apps do mesmo usuário; revisão independente de segurança. |
| **Art. 48** — incidentes | — | Definir procedimento e contato. |
| Riscos | Perda da chave (dados ilegíveis); exposição na tela bloqueada/widget; outro app Miau com a mesma sessão pode apagar a linha; modelo de e-mail compartilhado. | Aceitar ou mitigar cada risco por escrito. |

### Riscos e medidas

1. **Vazamento do banco**: conteúdo cifrado no aparelho; metadados
   expostos: `user_id`, `app_id`, revisão, datas e tamanho.
2. **Sessão roubada**: no protocolo novo, uma sessão sem credencial de
   dispositivo não autoriza ler ou gravar o backup. A revogação global e
   o registro de novo dispositivo exigem nova autenticação. Compromisso
   da sessão e da credencial juntos ainda permite causar indisponibilidade;
   o atacante precisa também da chave AES para decifrar ou criar um backup válido.
3. **Perda de aparelho**: chave no Keystore; sem bloqueio de tela, o app
   está acessível. Recomenda-se bloquear o aparelho.
4. **Perda da chave de recuperação**: backup irrecuperável (escolha
   consciente; explicar ao usuário).
5. **Conflitos entre aparelhos**: nunca mesclados em silêncio; resolução
   explícita por item.

---

*Pendências para liberar:* aprovação deste texto, contato da
controladora, eventuais transferências internacionais, retenção de inativos, idade mínima,
revisão independente de segurança e privacidade, execução do teste de
isolamento.

## Decisões propostas à mantenedora (não aprovadas)

- Manter o uso local sem conta e nunca enviar dados automaticamente sem consentimento vigente.
- Revogação global com exclusão do conteúdo remoto e possibilidade de repetir a operação por outro aparelho. Revogação apenas local continua separada.
- Sugerir 12 meses de inatividade, aviso prévio e prazo de resposta aos pedidos de titular conforme a legislação aplicável; definir a implementação antes de divulgar prazos. Alternativamente, não anunciar expiração automática até ela existir.
- Sugerir restringir a conta e o backup remoto a adultos enquanto não houver fluxo de responsável legal. Uso local e regras de idade exigem decisão e revisão própria.
- Confirmar controlador, canal de contato, operadores/subprocessadores, retenção efetiva de logs e incidentes. Nenhuma informação de contato foi inventada.

O código experimental e os testes com dados sintéticos não comprovam conformidade LGPD nem substituem avaliação jurídica e revisão independente. Não publicar este rascunho como política vigente.
