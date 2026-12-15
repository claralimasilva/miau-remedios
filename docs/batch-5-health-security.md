# Batch 5 — Segurança do backup de saúde

## Decisão de arquitetura (proposta, não publicada)

O token da Conta Miau identifica a conta, não o aplicativo que o usa.
Não confiar em app_id enviado pelo cliente, cabeçalhos customizados,
chave publicável ou user_metadata para comprovar identidade do app.
Uma chave de API embutida no APK também não é um segredo.

Preservar a tabela compartilhada para os outros apps. Para Remédios,
avaliar endpoint dedicado com autorização de dispositivo vinculada à
conta, prova de posse de chave de assinatura registrada por dispositivo,
revogação e confirmação explícita de novo dispositivo. Essa chave não
é a chave AES de recuperação. A autorização não prova sozinha que o
cliente é um APK oficial; atestação, se adotada, é defesa adicional.
Bloquear acesso direto de clientes à linha de saúde antes de ativar o
endpoint; não alterar as políticas compartilhadas sem testes de regressão.

## Contratos exigidos no servidor

- Validar sessão ativa, usuário, dispositivo autorizado e consentimento
  vigente, sem registrar token ou payload em logs.
- Validar envelope (versão, algoritmo, campos, base64, nonce de 12 bytes,
  tag de 16 bytes e limite de tamanho); servidor não tem a chave AES e
  não pode verificar a autenticidade do conteúdo cifrado.
- Escrita condicional por revisão observada; não permitir upsert sem CAS.
  Revisão monotônica, exclusão lógica sem conteúdo de saúde, e recriação
  só com confirmação autenticada da revisão do marcador.
- Marcador de exclusão precisa de metadado autenticado no protocolo:
  atualmente deleted fica DENTRO do envelope. Não alegar que o servidor
  consegue distingui-lo de um backup normal. Planejar migração versionada.
- Exclusão da conta: impedir novas escritas, revogar sessões e dispositivos,
  excluir conta e backups; testar JWT previamente emitido e requisições
  concorrentes. Não chamar função de produção para testar.
- Revogação local impede novos envios e descarta resposta tardia, mas
  não cancela pedido já entregue ao servidor. Revogação global precisa
  de controle servidor. Dados locais e alarmes não dependem de login.

## Verificação em ambiente isolado

Usar contas e dados fictícios. Não executar contra a tabela de produção.
Testar envelope malformado, texto claro, limite de tamanho, revisão
antiga, concorrência com dois dispositivos, marcador de exclusão e
recriação explícita, token revogado, revogação durante requisição,
isolamento A/B, tentativa via outro app, login e backup dos demais apps,
restauração com chave errada/correta e reinício após falha.

O script de laboratório adjacente valida somente a forma de envelope,
não criptografia, RLS, autorização ou concorrência de produção.

## Pendências de liberação

Contato do controlador, retenção/inatividade, idade mínima, efeitos da
revogação e política final precisam de decisão da mantenedora. Região
do banco confirmada em São Paulo, subprocessadores a conferir. Revisão
independente, testes físicos e testes do servidor dedicado obrigatórios.
Não habilitar healthCloudEnabled antes da aprovação explícita. Não houve
alteração do Supabase de produção neste PR.

## Implementação adicional no laboratório

O protocolo atual usa credencial aleatória por dispositivo, armazenada como hash no servidor; não implementa atestação nem assinatura assimétrica. O cliente experimental já usa o gateway dedicado. O marcador do novo protocolo é metadado do servidor; a integridade AES do snapshot é verificada pelo cliente. O laboratório de corte legado aplica política restritiva só ao app Remédios, prévia e conversão condicional, preservando revisão e bloqueando criação silenciosa. A migração real ainda depende da integração do fluxo de confirmação/decifração no cliente e da validação do ambiente. A exclusão compartilhada tem candidato de handler com logout global antes de apagar a conta, testado com Auth simulado. Nenhuma mudança foi aplicada ao Supabase de produção.
