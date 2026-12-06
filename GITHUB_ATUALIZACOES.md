# Publicar e receber atualizações pelo GitHub

O repositório público do aplicativo é `claralimasilva/miau-remedios`. O atualizador consulta a GitHub Release mais recente, baixa o APK e valida o SHA-256 antes de abrir o instalador do Android. A instalação ainda exige confirmação no próprio Android.

## Publicar uma versão

1. Atualize `version:` em `pubspec.yaml` quando necessário.
2. Envie as alterações para a branch `main`.
3. Em **Releases → Draft a new release**, crie uma tag no formato `vX.Y.Z`, apontando para `main`.
4. Publique a Release. O workflow `.github/workflows/release-apk.yml` será iniciado pela tag.
5. Aguarde o GitHub Actions terminar com sucesso e confira se a Release contém o APK e o arquivo `.sha256`.

O workflow define o `versionName` a partir da tag e calcula um `versionCode` crescente com o número da execução do Actions.

## Assinatura Android

O APK precisa ser assinado com o mesmo certificado da versão instalada no aparelho, caso contrário o Android não permitirá atualizar por cima. O workflow usa estes segredos do repositório (**Settings → Secrets and variables → Actions**):

- `ANDROID_KEYSTORE_BASE64`
- `ANDROID_STORE_PASSWORD`
- `ANDROID_KEY_ALIAS`
- `ANDROID_KEY_PASSWORD`

Não envie keystores, senhas ou tokens pelo chat e não os armazene no Git. Preserve o keystore original usado para assinar a versão instalada; gerar outro pode impedir atualizações.

## Atualizar pelo aplicativo

Em **Configurações → Verificar atualizações**, o app consulta a Release pública. Quando encontra uma versão superior, apresenta as notas, baixa o APK, verifica o SHA-256 e abre o instalador do Android. Na primeira utilização, talvez seja necessário autorizar a instalação de aplicativos desconhecidos para o Miau Remédios.

## Dados locais

Medicamentos, horários, histórico, estoque, moedas, skins e nome do perfil permanecem no armazenamento local do aparelho. O atualizador consulta apenas os metadados e arquivos das Releases públicas.
