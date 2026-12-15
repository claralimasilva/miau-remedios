# Validação e implantação de teste — Batch 5

**Não executar em miau-apps de produção.** O PR não publica funções nem
altera o banco compartilhado. Todas as contas, senhas e medicamentos do
ensaio devem ser fictícios. Não reutilizar credenciais de produção.

## Preparação

1. Selecionar um projeto Supabase de teste separado ou uma instalação local
   equivalente. Confirmar URL/ID em cada comando. Não criar recurso pago
   implicitamente. Revisar a versão do Auth e as colunas de auth.sessions.
2. Reproduzir a tabela compartilhada e as quatro políticas de proprietário,
   usando somente fixtures. Verificar também FK para auth.users, constraints,
   gatilhos de revisão, grants e funções RPC existentes. Não copiar dados reais.
3. Executar as versões de `core.sql` e `legacy-cutover.sql` revisadas no
   projeto isolado; gerar migração formal por meio do Supabase CLI após
   validação. Não são migrações automáticas do repositório.
4. Configurar role LOGIN dedicada, sem BYPASSRLS, sem superusuário e sem
   acesso direto a tabelas; conceder apenas membership em miau_health_gateway.
   Usar segredo exclusivo, TLS verificado e pooler apropriado. Conferir
   grants/advisors e rotação de segredos. O segredo nunca entra no APK.
5. Montar `deno-entrypoint.mjs` + `gateway.mjs` como função `miau-health`.
   Gerar lockfile Deno, verificar versão do driver, configurar limites de
   requisição e taxa, timeout, logs sem corpo/segredos e verificar Auth no
   gateway. Não desabilitar autenticação para contornar erros de JWT.
6. Montar `delete-account-entrypoint.mjs` + `delete-account.mjs` no projeto
   de teste como `delete-miau-account`, com
   MIAU_ALLOW_STAGING_ACCOUNT_DELETE=true. O adapter recusa a URL conhecida
   de produção. Verificar revogação global e hard delete com Auth real.
7. Gerar APK debug com MIAU_HEALTH_CLOUD_DEBUG=true,
   MIAU_HEALTH_TEST_ORIGIN e MIAU_HEALTH_TEST_KEY desse projeto. Não instalar
   sobre um aparelho com registros reais; usar emulador/instalação limpa.

## Matriz de aceite com contas A e B e aparelhos fictícios A1/A2

- Login, logout e renovação: expiração, sessão revogada, troca de conta,
  mesma conta em dois aparelhos e falhas de rede.
- Enroll: senha inválida e MFA, consentimento não aceito, credencial de A1
  usada com JWT de B, perda do dispositivo e nova autorização.
- Backup: criar explicitamente, decifrar com chave correta e recusar chave
  errada, sincronização concorrente e conflitos, exclusões preservadas.
- Migração: snapshot legado e marcador legado, revisão antiga, falha entre
  prévia e confirmação, recuperação da resposta perdida, não tocar dados locais.
- Revogação global: outro aparelho, sem credencial, erro de rede, repetição;
  tentar gravar com credenciais antigas e sessão revogada; manter dados locais.
- Exclusão de conta: senha/identidade erradas, logout global falha, delete falha,
  escrita concorrente, JWT antigo e novo login concorrente; verificar remoção
  dos dados da conta fictícia em todos os aplicativos e preservação de B.
- Testar CRUD completo nos outros aplicativos Miau com as mesmas policies,
  incluindo tentativa de alterar app_id e acesso via PostgREST com JWT antigo.
- Conferir alarmes, widgets, histórico e recuperação local em Android.

## Rollback e critérios de release

Em teste, destruir somente o ambiente descartável após os ensaios. Em produção,
se aprovado, fazer backup cifrado controlado, janela de manutenção, congelar
escrita antiga e validar o novo endpoint antes de ativar o cliente. Não
reabrir o acesso legado após conversões: planejar reconciliação por revisão
e consentimento. O APK continua bloqueado até aprovação explícita,
resultados de testes físicos e de Auth real, revisão independente, decisão
de retenção/idade/contato e política de privacidade final. Nenhum resultado
do laboratório equivale a aprovação para publicar.
