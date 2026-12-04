# Publicar e receber atualizações pelo GitHub

O botão **Verificar atualizações** do Miau Remédios consulta a GitHub Release mais recente do repositório público `claralimasilva/miau-remedios`. Ao encontrar uma versão superior, mostra as notas, baixa o APK, valida o SHA-256 e abre o instalador do Android. O usuário ainda confirma a instalação no Android.

## 1. Criar o repositório

O repositório `claralimasilva/miau-remedios` ainda precisa ser criado na conta GitHub. Crie-o como **público**, com esse nome exato, sem adicionar README, `.gitignore` ou licença automática. O atualizador consulta a API pública do GitHub; não coloque um token privado dentro do APK, pois ele poderia ser extraído.

## 2. Enviar o projeto completo

No Fedora, depois de extrair a atualização e preservar a pasta Android já gerada, entre na raiz do projeto. A pasta `android/` (exceto `local.properties`, `key.properties`, `*.jks` e diretórios de build) precisa fazer parte do repositório, porque o GitHub Actions compila o APK. Execute:

```bash
git init -b main
git add .
git status
# Confira que não há keystore, senhas, local.properties ou dados pessoais.
git commit -m "Publica Miau Remédios 1.0.14"
git remote add origin https://github.com/claralimasilva/miau-remedios.git
git push -u origin main
```

Se a pasta já for um repositório Git, não repita `git init`; configure apenas o remote e faça commit/push das alterações.

## 3. Preservar a assinatura do aplicativo instalado

O APK publicado precisa ser assinado com **o mesmo certificado** da versão instalada no celular. Caso contrário, o Android recusará a atualização por cima. Antes de configurar o CI, compare a impressão digital do APK atual com o keystore que será usado no GitHub Actions:

```bash
APK="build/app/outputs/flutter-apk/miau-remedios-1.0.14.apk"
APKSIGNER="$(find "$HOME/Android/Sdk/build-tools" -type f -name apksigner | sort -V | tail -n1)"
"$APKSIGNER" verify --print-certs "$APK"
keytool -list -v -keystore "$HOME/.android/debug.keystore" \
  -storepass android -alias androiddebugkey
```

Compare o SHA-256 do certificado exibido pelo `apksigner` com o do `keytool`. Só use o `debug.keystore` se os certificados realmente coincidirem. Se o APK atual foi assinado com outro keystore, use esse arquivo original. Não gere uma chave nova para a atualização.

## 4. Configurar os segredos do GitHub Actions

No repositório, abra **Settings → Secrets and variables → Actions → New repository secret** e crie:

- `ANDROID_KEYSTORE_BASE64`: conteúdo Base64 do keystore correspondente ao APK instalado. No Fedora, gere localmente com `base64 -w0 caminho/do/keystore.jks` e cole diretamente no formulário do GitHub; não envie esse conteúdo pelo chat e não o salve no Git.
- `ANDROID_STORE_PASSWORD`: senha do keystore.
- `ANDROID_KEY_ALIAS`: alias da chave.
- `ANDROID_KEY_PASSWORD`: senha da chave.

O workflow `.github/workflows/release-apk.yml` usa esses segredos para assinar o APK. O `.gitignore` protege os arquivos locais `android/key.properties` e `android/upload-keystore.jks`; nunca os remova dessa proteção.

## 5. Publicar a primeira atualização

O APK local desta versão é `1.0.14`. Depois de enviar o código e configurar os segredos, publique a próxima versão com uma tag, por exemplo:

```bash
git tag v1.0.15
git push origin v1.0.15
```

O GitHub Actions compila o APK, gera o SHA-256 e cria uma GitHub Release com os assets `miau-remedios-1.0.15.apk` e `miau-remedios-1.0.15.apk.sha256`. A versão de build do Android é definida como `1000 + GITHUB_RUN_NUMBER` para ficar acima dos builds locais atuais.

Nas versões instaladas, abra **Configurações → Verificar atualizações**. O botão consulta a Release, compara versões, baixa o APK e verifica o SHA-256. Na primeira utilização, o Android pode pedir que o usuário permita instalar aplicativos desconhecidos para o Miau Remédios; depois, ainda será necessário confirmar a instalação.

## Dados locais e privacidade

O atualizador consulta somente metadados e arquivos de Releases públicas. Medicamentos, horários, histórico, estoque, moedas, skins e nome continuam no armazenamento local e não são enviados ao GitHub.
