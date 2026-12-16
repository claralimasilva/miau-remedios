# Miau Remédios

Aplicativo Flutter para organizar medicamentos, acompanhar horários de uso e manter um histórico dos registros de doses.

## Sobre o projeto

O Miau Remédios foi desenvolvido para ajudar no acompanhamento da rotina de medicamentos por meio de uma interface simples e de recursos de organização e registro.

Entre os recursos do aplicativo estão:

- Cadastro e gerenciamento de medicamentos, com um ou mais horários.
- Frequências: diária, dias da semana, a cada N dias, mensal, cartela com pausa e uso eventual, com início e término opcional ([detalhes](docs/frequencias.md)).
- Notificações locais no fuso do aparelho, sem o nome do medicamento no título da tela bloqueada.
- Quatro modos de lembrete: Som Miau, Alarme, Miau + alarme e Apenas notificação.
- Intervalos contínuos com âncora temporal e sugestões de horários sem alterar o intervalo prescrito.
- Despertador dedicado com opções de desligar e adiar ([detalhes](docs/batch-2-despertador.md)).
- Registro das doses, histórico, relatórios e PDF. Pausas e uso eventual não contam contra a adesão.
- Widget de tela inicial com a próxima dose.
- Perfil, moedas e loja do gatinho ([detalhes](docs/loja.md)).

Na primeira abertura, uma apresentação guiada explica os medicamentos, lembretes, histórico, relatórios e personalização. A Conta Miau é opcional; a apresentação pode ser pulada.

## Capturas de tela

As imagens mostram o app com dados fictícios, em uma versão anterior ao despertador e ao editor de intervalos. Consulte o [roteiro de atualização visual](docs/batch-7-visual.md) para gerar novas capturas.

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
- `flutter_local_notifications` e `flutter_timezone` para lembretes locais
- `shared_preferences` para armazenamento local
- `flutter_secure_storage` e `cryptography` para a Conta Miau (opcional)

## Dados e privacidade

Os dados do aplicativo, como medicamentos, perfil e histórico, são armazenados localmente no dispositivo. O projeto não utiliza o GitHub para sincronizar dados pessoais.

## Conta Miau (prévia de segurança)

A conta é opcional e separada do armazenamento de medicamentos. O app funciona inteiro offline. O backup cifrado de ponta a ponta já está implementado, mas continua **bloqueado nas versões publicadas** até aprovação. Para testar em build de debug, use `flutter run --debug --dart-define=MIAU_HEALTH_CLOUD_DEBUG=true`. Consulte [a documentação da conta](docs/conta.md) e [o plano de segurança](docs/cloud-security.md). A exclusão integral da conta afeta todos os aplicativos Miau.

A autenticação unificada e a ativação condicionada do Google estão documentadas em [Conta Miau unificada](docs/conta-miau-unificada.md). O código de confirmação mantém o acesso por e-mail e o funcionamento offline.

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

O atualizador Android usa um manifesto estático com cache de cinco minutos e verificação SHA-256 antes da instalação. Consulte [o procedimento de publicação e configuração do GitHub Pages](GITHUB_ATUALIZACOES.md).

O repositório possui um workflow do GitHub Actions em `.github/workflows/release-apk.yml`. O envio de uma tag no formato `vX.Y.Z` inicia a compilação e a publicação do APK como uma GitHub Release.

Para configurar ou manter esse processo, consulte [GITHUB_ATUALIZACOES.md](GITHUB_ATUALIZACOES.md). A publicação exige que os segredos de assinatura Android estejam configurados no repositório. Não armazene keystores, senhas ou tokens no controle de versão.

## Créditos

O áudio de notificação utilizado pelo aplicativo está documentado em [AUDIO_CREDITS.txt](AUDIO_CREDITS.txt).
