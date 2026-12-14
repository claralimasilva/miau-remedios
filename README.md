# Miau Remédios

Aplicativo Flutter para organizar medicamentos, acompanhar horários de uso e manter um histórico dos registros de doses.

## Sobre o projeto

O Miau Remédios foi desenvolvido para ajudar no acompanhamento da rotina de medicamentos por meio de uma interface simples e de recursos de organização e registro.

Entre os recursos do aplicativo estão:

- Cadastro e gerenciamento de medicamentos.
- Configuração de um ou mais horários para cada medicamento.
- Notificações locais para lembrar os horários cadastrados.
- Registro das doses e consulta ao histórico.
- Relatórios para acompanhar os registros ao longo do tempo.
- Perfil, moedas e opções de personalização.

## Capturas de tela

As imagens mostram o app com dados fictícios.

### Modo claro

<table>
  <tr>
    <th>Doses de hoje</th>
    <th>Cadastro de medicamento</th>
    <th>Relatórios</th>
  </tr>
  <tr>
    <td><img src="docs/capturas/doses.png" width="240" alt="Tela Início com horários e status das doses de hoje"></td>
    <td><img src="docs/capturas/cadastro.png" width="240" alt="Formulário de cadastro com campos de dose, estoque e horários diários"></td>
    <td><img src="docs/capturas/relatorios.png" width="240" alt="Relatórios com filtros de período, exportação e resumo das doses registradas"></td>
  </tr>
</table>

### Modo escuro

<table>
  <tr>
    <th>Doses de hoje</th>
    <th>Cadastro de medicamento</th>
    <th>Relatórios</th>
  </tr>
  <tr>
    <td><img src="docs/capturas/doses-escuro.png" width="240" alt="Tela Início com horários e status das doses de hoje, em modo escuro"></td>
    <td><img src="docs/capturas/cadastro-escuro.png" width="240" alt="Formulário de cadastro com campos de dose, estoque e horários diários, em modo escuro"></td>
    <td><img src="docs/capturas/relatorios-escuro.png" width="240" alt="Relatórios com filtros de período, exportação e resumo das doses registradas, em modo escuro"></td>
  </tr>
</table>

## Tecnologias

- Flutter e Dart
- Android
- `flutter_local_notifications` para notificações locais
- `shared_preferences` para armazenamento local

## Dados e privacidade

Os dados do aplicativo, como medicamentos, perfil e histórico, são armazenados localmente no dispositivo. O projeto não utiliza o GitHub para sincronizar dados pessoais.

## Conta Miau (prévia de segurança)

A conta é opcional e separada do armazenamento de medicamentos. O aplicativo mantém o funcionamento local. O envio de dados de saúde está bloqueado nesta etapa; consulte [o plano de segurança](docs/cloud-security.md). A exclusão integral da conta afeta todos os aplicativos Miau.

## Executar o projeto

Com o Flutter instalado e configurado, na raiz do repositório execute:

```bash
flutter pub get
flutter run
```

## Gerar APK no Fedora

Na raiz do projeto, execute:

```bash
bash scripts/gerar_apk.sh
```

O APK de release é gerado em:

```text
build/app/outputs/flutter-apk/
```

O nome do arquivo é definido pelo script e pela versão configurada em `pubspec.yaml`.

## Publicação de versões

O repositório possui um workflow do GitHub Actions em `.github/workflows/release-apk.yml`. O envio de uma tag no formato `vX.Y.Z` inicia a compilação e a publicação do APK como uma GitHub Release.

Para configurar ou manter esse processo, consulte [GITHUB_ATUALIZACOES.md](GITHUB_ATUALIZACOES.md). A publicação exige que os segredos de assinatura Android estejam configurados no repositório. Não armazene keystores, senhas ou tokens no controle de versão.

## Créditos

O áudio de notificação utilizado pelo aplicativo está documentado em [AUDIO_CREDITS.txt](AUDIO_CREDITS.txt).
