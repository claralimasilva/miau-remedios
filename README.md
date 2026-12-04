# Miau Remédios — versão 1.0.14

## Novidades desta versão

- Um medicamento pode ter vários horários no mesmo dia (por exemplo, 07:00, 13:00 e 21:00); cada horário é uma dose independente.
- Cada horário recebe um alarme diário independente, com identificador próprio.
- A tela inicial mostra cada horário como uma dose separada, e a progressão diária considera a quantidade de horários cadastrados.
- Cada dose pode ser registrada/desfeita independentemente; o histórico identifica a dose pelo medicamento, data e horário previsto. Ao marcar, o app também registra a hora real da tomada, que pode ser corrigida no histórico.
- O histórico e os relatórios continuam organizados por data, com registro do horário real da tomada.
- As notificações antigas de versões anteriores são canceladas durante a migração para evitar lembretes duplicados.
- Configurações agora incluem **Verificar atualizações**, que consulta as GitHub Releases, compara a versão instalada, baixa o APK e valida seu SHA-256 antes de abrir o instalador do Android.
- O instalador do Android ainda exige confirmação do usuário. Na primeira atualização, o Android também pode pedir autorização para instalar aplicativos desconhecidos.

## Compatibilidade e dados

- Medicamentos salvos nas versões anteriores são migrados automaticamente: o horário antigo vira o primeiro horário do novo esquema.
- Medicamentos, perfil, moedas, skins e histórico continuam armazenados localmente no aparelho. Não há sincronização de dados pessoais com o GitHub.
- O APK de atualização precisa manter o mesmo `applicationId` e a mesma chave de assinatura da instalação existente, caso contrário o Android não permitirá atualizar por cima.

## Gerar APK no Fedora

Extraia o ZIP sobre o projeto existente, preservando a pasta `android` e o `applicationId`. Na raiz do projeto execute:

```bash
bash scripts/gerar_apk.sh
```

O script executa a configuração Android, `flutter clean`, `flutter pub get` e `flutter build apk --release`. O nome final é derivado automaticamente da versão em `pubspec.yaml`, por exemplo:

`build/app/outputs/flutter-apk/miau-remedios-1.0.14.apk`

## Atualizações pelo GitHub

O atualizador está apontado para o repositório público `claralimasilva/miau-remedios`. O botão só poderá encontrar atualizações depois que esse repositório for criado, receber o código-fonte e tiver Releases com um APK compatível. O workflow `.github/workflows/release-apk.yml` compila e publica o APK quando uma tag `vX.Y.Z` é enviada.

Leia `GITHUB_ATUALIZACOES.md` antes de configurar a primeira publicação. Em especial, confirme a chave que assina o APK atual: o GitHub Actions precisa usar a mesma chave. Não envie keystore, senhas ou tokens para o repositório nem para o chat.

## Som das notificações

O áudio `android-res/raw/miau_alerta.wav` é o Sweet Kitty Meow do Mixkit. Consulte `AUDIO_CREDITS.txt` para a origem e licença.
