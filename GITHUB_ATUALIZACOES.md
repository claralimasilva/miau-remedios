# Publicar e receber atualizações pelo GitHub

O repositório público do aplicativo é `claralimasilva/miau-remedios`. O atualizador consulta o manifesto estático da versão publicada, baixa o APK indicado e valida o SHA-256 antes de abrir o instalador do Android. A instalação ainda exige confirmação no próprio Android.

## Publicar uma versão

1. Atualize `version:` em `pubspec.yaml` quando necessário.
2. Envie as alterações para a branch `main`.
3. Em **Releases → Draft a new release**, crie uma tag no formato `vX.Y.Z`, apontando para `main`.
4. Publique a Release. O workflow `.github/workflows/release-apk.yml` será iniciado pela tag.
5. Aguarde o GitHub Actions terminar com sucesso e confira se a Release contém o APK e o arquivo `.sha256`.

As duas rotas de publicação (automática após testes e manual por tag) incluem também o asset `version.json` e solicitam o workflow `android-version-pages.yml`.

O workflow define o `versionName` a partir da tag e calcula um `versionCode` crescente com o número da execução do Actions.

## Assinatura Android

O APK precisa ser assinado com o mesmo certificado da versão instalada no aparelho, caso contrário o Android não permitirá atualizar por cima. O workflow usa estes segredos do repositório (**Settings → Secrets and variables → Actions**):

- `ANDROID_KEYSTORE_BASE64`
- `ANDROID_STORE_PASSWORD`
- `ANDROID_KEY_ALIAS`
- `ANDROID_KEY_PASSWORD`

Não envie keystores, senhas ou tokens pelo chat e não os armazene no Git. Preserve o keystore original usado para assinar a versão instalada; gerar outro pode impedir atualizações.

## Atualizar pelo aplicativo

Em **Ajustes → Verificar atualizações**, o app consulta o manifesto público; a mesma consulta ocorre automaticamente ao abrir. Quando encontra uma versão superior, apresenta as notas, baixa o APK, verifica o SHA-256 e abre o instalador do Android. Na primeira utilização, talvez seja necessário autorizar a instalação de aplicativos desconhecidos para o Miau Remédios.

## Dados locais

Medicamentos, horários, histórico, estoque, moedas, skins e nome do perfil permanecem no armazenamento local do aparelho. O atualizador consulta apenas os metadados e arquivos das Releases públicas.


## Manifesto estático

- Principal: https://claralimasilva.github.io/miau-remedios/version.json
- Alternativa: https://github.com/claralimasilva/miau-remedios/releases/latest/download/version.json
- O manifesto identifica o app, a tag estável, a URL do APK versionado, a URL do checksum, o SHA-256 e as notas amigáveis. O APK precisa corresponder ao hash antes de abrir o instalador.
- A consulta usa cache local de cinco minutos e respeita Retry-After e X-RateLimit-Reset por fonte. Uma falha de consulta não é apresentada como “já atualizado”.
- Em Settings → Pages, selecione GitHub Actions como Source, caso ainda não esteja habilitado. O workflow Publish Android version manifest pode ser executado manualmente após uma release completa.
- A publicação Pages seleciona a maior versão estável efetivamente publicada, com APK, checksum e manifesto; não utiliza a versão do pubspec ou uma compilação web.
- O Miau Remédios atualmente é Android; não há PWA para alterar. Se uma PWA for criada, mantenha version.json fora do cache offline e preserve o manifesto publicado durante o deploy.
- Não é necessário token no aplicativo. O token temporário do Actions é usado exclusivamente pelos workflows. A assinatura e o identificador Android continuam os mesmos.
- As versões antigas do aplicativo continuam usando o mecanismo anterior até instalar a primeira versão que contém esta correção.
