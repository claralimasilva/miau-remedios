# Changelog

## [Não lançado]

## [1.0.55] - 2026-12-30

### Novidades

- Registro de dose avulsa

### Correções

- Protect ad-hoc stock units and confirm save results
- Atomic ad-hoc persistence and versioned health sync compatibility

[Comparação completa](https://github.com/claralimasilva/miau-remedios/compare/v1.0.54...aa6622aefa912665174b8029fa2f556f7618b27c)

## [1.0.54] - 2026-12-30

### Correções

- Correções verificadas da auditoria de uso real
- Commit dose history, stock and coins together before UX confirmation
- Preserve legacy Flutter long coin values in native storage and widget
- Serialize concurrent dose registrations without rejecting distinct doses

[Comparação completa](https://github.com/claralimasilva/miau-remedios/compare/v1.0.53...d700964d1cd13d9fc19facef7c0afe0d99798d5c)

## [1.0.53] - 2026-12-29

- Melhorias internas e correções de estabilidade.

[Comparação completa](https://github.com/claralimasilva/miau-remedios/compare/v1.0.52...37dcea8be231b01ff4ae8e080fc71f7fb1e05cde)

## [1.0.52] - 2026-12-29

- Nova aba **Canetas**: catálogo de canetas com registro ativo na Anvisa (nome, princípio ativo, apresentação, concentração, registro, fonte e data de consulta), com indicações de diabetes separadas das de controle de peso e botão "Ver bula oficial".
- Registro das aplicações realizadas (dose informada por você, data, hora e local), sintomas com intensidade, peso, medidas e estoque, com histórico, gráfico de peso e relatório em CSV ou PDF para levar ao médico.
- Curva educativa normalizada baseada nos parâmetros verificados da bula, independente das aplicações do diário. Sem concentração individual, dose recomendada ou previsão de horário.
- Seleção limitada às seis apresentações com correspondência comercial documentada de Saxenda e Wegovy; demais sinalizadas como não verificadas, sem escolha automática ou estimativa para novos cadastros personalizados. Indicações de imprensa ficam como "a confirmar". Lançamento da aba bloqueado até revisão da evidência.
- Os dados da aba ficam apenas no aparelho e ainda não entram no backup.

[Comparação completa](https://github.com/claralimasilva/miau-remedios/compare/v1.0.51...d3c1619c1a9a35649d580179cba677a75bbc535f)

## [1.0.51] - 2026-12-25

- Melhorias internas e correções de estabilidade.

[Comparação completa](https://github.com/claralimasilva/miau-remedios/compare/v1.0.50...886f495ec5be2a94cc1deaeea342e24b47d3e073)

## [1.0.50] - 2026-12-18

- Melhorias internas e correções de estabilidade.

[Comparação completa](https://github.com/claralimasilva/miau-remedios/compare/v1.0.49...03e85bea96cac3f5720016ca46660ab73857512c)

## [1.0.49] - 2026-12-16

- Backup criptografado manual ou automático semanal (opcional), com restauração pela Conta Miau em outro aparelho.
- Correção de novidades repetidas nos avisos de atualização.

[Comparação completa](https://github.com/claralimasilva/miau-remedios/compare/v1.0.48...f98e9cea1e1b048b4fc6b712711234d1b7bf5a00)

## [1.0.48] - 2026-12-16

### Correções

- Informa quando o acesso Google não está habilitado no APK

[Comparação completa](https://github.com/claralimasilva/miau-remedios/compare/v1.0.47...6d3cbc80dadd5e58dfbe54e812a007302baa9f3f)

## [1.0.47] - 2026-12-16

### Novidades

- Preparação do acesso à Conta Miau pelo login central.

[Comparação completa](https://github.com/claralimasilva/miau-remedios/compare/v1.0.46...32ea4e48bb74dc7ee166604b059438d33f823276)

## [1.0.46] - 2026-12-16

- Nova apresentação em quatro etapas com instruções sobre medicamentos, alarmes, histórico, relatórios, gatinho e Conta Miau opcional.

- Confirmação da Conta Miau por código com intervalo de reenvio e preenchimento automático.
- Acesso opcional à conta na tela de boas-vindas, com confirmação ao sair e preservação dos dados locais.
- Preparação do login central pelo Google, com sessão segura e retorno Android; ativação condicionada à validação da infraestrutura.

[Comparação completa](https://github.com/claralimasilva/miau-remedios/compare/v1.0.45...466ec88f4cc8951f40761d43947a92eb1f4c0b43)

## [1.0.45] - 2026-12-16

- Verificação e download de atualizações sem depender do limite da API pública do GitHub, com validação de integridade antes de abrir o instalador Android.

[Comparação completa](https://github.com/claralimasilva/miau-remedios/compare/v1.0.44...eeb979e8731959016134e275a9b61a4fed28fb89)

## [1.0.44] - 2026-12-15

- Retirada da coroa de flores da loja e dos gatinhos, preservando registros de compras antigas e saldo.

- Loja mais legível em telas pequenas e com fontes ampliadas, com prévias adaptáveis.
- A aparência Agenda em dia não sobrepõe dois laços; os acessórios comprados continuam guardados.
- Melhoria no contraste dos textos secundários no tema claro e atualização da documentação.

[Comparação completa](https://github.com/claralimasilva/miau-remedios/compare/v1.0.43...f4294be85022737085deb02b6da7314dac30703a)

## [1.0.43] - 2026-12-15

### Correções

- Retain settings dose count outside home snapshot
- Bound PDF metric cards in multipage report

### Desempenho

- Index dose history per operation and avoid redundant alarm allocations
- Lazy tab rendering, reusable themes and indexed Android widget
- Serialize local preference writes and streamline report aggregation

[Comparação completa](https://github.com/claralimasilva/miau-remedios/compare/v1.0.42...36079d2a38664fb809b4570ba8698f21ec925147)

## [1.0.42] - 2026-12-15

- Reforço das verificações de sessão e consentimento da Conta Miau; proteção contra respostas atrasadas e troca de conta.
- Infraestrutura experimental e testes isolados para segurança do backup cifrado. O envio de dados de saúde continua desativado nas versões publicadas.

[Comparação completa](https://github.com/claralimasilva/miau-remedios/compare/v1.0.41...2585bfeecf4b868e524cde9d2581774212672c21)

## [1.0.41] - 2026-12-15

- Recuperação de senha preparada para concluir a troca antes de guardar a nova sessão; ativação depende do modelo de e-mail compartilhado.
- Respostas atrasadas de renovação não desconectam uma conta recém-conectada.

[Comparação completa](https://github.com/claralimasilva/miau-remedios/compare/v1.0.40...cb4f6a8743c42fe199b5ab8c2c9fd13620f8363f)

## [1.0.40] - 2026-12-15

- Edição das datas de tratamentos por intervalo sem perder a âncora original.
- Prévia e sugestões respeitam o término e preservam os horários fixos ao alternar modos.
- Planejamento de lembretes reutiliza ocorrências por medicamento e dia.

- Despertador com controles nativos na tela bloqueada, sem mostrar dados dos medicamentos.
- Verificação automática dos três sons no APK Android construído a partir de um checkout limpo.

- Ações de notificações de outras doses não aguardam o fechamento do despertador.
- O som contínuo é interrompido quando o despertador deixa de estar visível.
- Erros de adiamento informam se a dose deixou de estar pendente, se faltam permissões ou se houve falha no agendamento.

[Comparação completa](https://github.com/claralimasilva/miau-remedios/compare/v1.0.39...bd8800dbbcb450bc04a9c143f8e32f89696f2b71)

## [1.0.39] - 2026-12-15

### Novidades

- Keep absolute UTC identity across continuous dose planning and history
- Preserve widget UTC identity and test DST folds and shared alarm capacity

### Correções

- Version health backups and sync snapshots for interval-aware clients
- Preserve scheduled date in manual dose records and actual time edits
- Carry UTC through notification actions and enforce a shared pending alarm budget
- Initialize timezones before loading and reserve capacity for snoozes
- Inject alarm capacity checks in widget tests and type UTC history fixtures
- Register generated alarm WAV with AGP variant resources

[Comparação completa](https://github.com/claralimasilva/miau-remedios/compare/v1.0.38...134ab6283c546151ccee7653773b561ee0dc5ad5)

## [1.0.38] - 2026-12-15

### Novidades

- Modos de lembrete e sugestão de horários por intervalo
- Persist continuous intervals across midnight and plan dated doses
- Dedicated alarm screen, looping sound and snooze reconciliation

### Correções

- Use dated occurrences in manual history and preserve future alarms

[Comparação completa](https://github.com/claralimasilva/miau-remedios/compare/v1.0.37...5d95a41ec7b0c1b439332ef2f95e2dc0757356d4)

## [1.0.37] - 2026-12-15

- Melhorias internas e correções de estabilidade.

[Comparação completa](https://github.com/claralimasilva/miau-remedios/compare/v1.0.36...25c8631ee13a533227f6806ea7a5cb7d49dc2463)

## [1.0.36] - 2026-12-15

### Novidades

- Novas frequências: dias da semana, a cada N dias (como semanal ou troca de adesivo), mensal, cartela com pausa e uso eventual, todas com início e término opcional.
- O cadastro mostra uma prévia das próximas doses, e a lista mostra o dia da cartela e quando começa a próxima.
- Mudanças na frequência ou nos horários valem a partir do dia da alteração, sem mudar o histórico anterior.
- Uso eventual sem lembretes, registrado com um toque. Ele não conta na adesão nem rende moedas.
- Novo visual do gatinho com ilustrações em todo o app, no widget e no ícone (sem bordas brancas).
- Loja renovada: raças, novas aparências temáticas (Hora da injeção, Agenda em dia e Soninho) e acessórios, com prévia antes de comprar.
- Na loja, agora dá para voltar ao gato padrão e tirar o acessório.
- Conta Miau opcional: confirmação de e-mail e sessão renovada automaticamente. O backup na nuvem continua desativado nesta versão.

### Correções

- Os lembretes seguem o fuso horário do aparelho e se reorganizam sozinhos quando a data, a hora ou o fuso mudam, depois de reiniciar o celular ou atualizar o app.
- O nome do medicamento não aparece mais na tela bloqueada, em nenhuma notificação.
- Quem tem muitos horários não perde mais lembretes em silêncio: o app avisa quando o limite de alarmes do Android impede agendar algum.
- Dias de pausa e dias sem dose prevista não aparecem mais como doses esquecidas nem diminuem a adesão.
- Perfil e tema são mantidos durante a restauração de um backup local.
- Menos dados pessoais em registros internos de diagnóstico.

[Comparação completa](https://github.com/claralimasilva/miau-remedios/compare/v1.0.35...cc807d5cb5cbf577026a53650de30e78b987f4de)

## [1.0.35] - 2026-12-10

### Documentação

- Atualiza changelog v1.0.34 [skip ci]
- Adiciona capturas do Miau Remédios ao README
- Inclui capturas em modo escuro no README

[Comparação completa](https://github.com/claralimasilva/miau-remedios/compare/v1.0.34...3c3a0e57281a23612bbae4f477efe73e8b1dc559)

## [1.0.34] - 2026-12-08

### Documentação

- Atualiza changelog v1.0.33 [skip ci]

### Outras melhorias

- Redesign PDF report with Miau pink cards and health summary
- Fix PDF report Dart string interpolation

[Comparação completa](https://github.com/claralimasilva/miau-remedios/compare/v1.0.33...40f16bdb5748252d191ab6102d64ee4a852cba98)

## [1.0.33] - 2026-12-08

### Documentação

- Atualiza changelog v1.0.32 [skip ci]

### Outras melhorias

- Clean stale reminders and deduplicate dose history
- Preserve dose history while normalizing saves
- Consolidate duplicate widget dose records
- Test duplicate dose history normalization
- Fix dose normalization test ordering expectation
- Clear obsolete follow-up notifications already displayed
- Avoid false historical misses after schedule changes
- Test historical schedule mismatch reporting

[Comparação completa](https://github.com/claralimasilva/miau-remedios/compare/v1.0.32...288ce5acbffd20be8758297a41bcd4af57903d87)

## [1.0.32] - 2026-12-07

### Documentação

- Atualiza changelog v1.0.31 [skip ci]

### Outras melhorias

- Add average dose-time suggestions to reports
- Test average dose-time suggestions and edge cases
- Fix syntax in dose-time suggestion test
- Use integer minute difference in dose-time suggestions
- Fix malformed DoseRecord test syntax

[Comparação completa](https://github.com/claralimasilva/miau-remedios/compare/v1.0.31...f51d60970c37c468ff91550c2fd1db842dc69f56)

## [1.0.31] - 2026-12-06

### Documentação

- Atualiza changelog v1.0.30 [skip ci]

### Outras melhorias

- Make dialogs use a quick bubbly pop transition
- Add unit tests for medication models and dose calculations
- Fix dialog transition compatibility with Flutter SDK

[Comparação completa](https://github.com/claralimasilva/miau-remedios/compare/v1.0.30...d35b48971c281dde2fef7b7bdab328d9e7a73fd6)

## [1.0.30] - 2026-12-06

### Novidades

- Melhorar changelog e diálogos animados

### Correções

- Separar contador no cabeçalho do widget
- Corrigir leitura do changelog e animação do popup
- Preservar metadados do build ao atualizar changelog
- Ocultar link técnico no popup de changelog
- Tornar leitura de seções do changelog mais robusta
- Reparar parser de seções do changelog
- Restaurar e estabilizar leitura do changelog
- Corrigir escapes do parser e animação do popup
- Corrigir parser Dart do changelog
- Estabilizar parser do changelog
- Restaurar arquivo principal e corrigir parser do changelog

### Documentação

- Adicionar changelog versionado

### Outras melhorias

- Gerar changelog versionado automaticamente
- Adicionar gerador de changelog por versão

[Comparação completa](https://github.com/claralimasilva/miau-remedios/compare/v1.0.29...9095010ae8e0effb5fe876a0bb2452c20ac70bce)

As alterações de cada versão são geradas automaticamente a partir dos commits incluídos na publicação.
