# Código do Miau Remédios

`main.dart` é uma biblioteca dividida em `part`s, para que cada área possa ser editada isoladamente:

| Arquivo | Conteúdo |
|---|---|
| `main.dart` | Inicialização, tema, telas Início, Histórico e Relatórios, ponto de entrada em segundo plano `miauBackgroundReconcile` |
| `models/medication.dart` | `Medication`, `DoseRecord`, formas de apresentação, sugestões de horário |
| `store/medication_store.dart` | `MedicationStore`: persistência local, registro de doses, backup (`schemaVersion` 3; importa 1/2), dados do widget |
| `screens/medication_dialog.dart`, `screens/schedule_editor.dart` | Lista, cadastro e editor de frequência com prévia |
| `notifications/notification_service.dart` | Notificações, adiamento, reconciliação de alarmes por diferença |
| `mascot/` | Mascote, catálogo e loja |
| `pens/` | Aba Canetas: catálogo, diário local, estimativa teórica e relatório (veja `docs/canetas.md`) |
| `app_update_service.dart` | Atualização pelo GitHub Releases |

Bibliotecas independentes, testáveis sem Flutter UI:

- `medication_schedule.dart`: regras de calendário e versões de agenda. É a fonte única da agenda.
- `notifications/alarm_planner.dart`: plano de alarmes com orçamento, janela móvel e IDs estáveis.
- `notifications/timezone.dart`: fuso do aparelho.
- `miau_account.dart`, `miau_http.dart`, `health_*.dart`: Conta Miau, cifragem, sincronização e consentimento. O envio de dados de saúde fica bloqueado em release.

O widget Android (`MedicationWidgetProvider.kt`) só lê `widget_occurrences_v1`, gravado pelo app. Ele nunca calcula a agenda.

O mascote (`CatFace`, em `mascot/cat_painter.dart`) usa as ilustrações de `assets/miau/`, cópias derivadas de `assets/images/` geradas por `scripts/gerar_imagens.py`. O catálogo da loja, a tabela de posição dos acessórios por skin e a loja (`mascot/shop.dart`) ficam na mesma pasta. Para conferir todas as combinações, rode `flutter test --run-skipped --tags sheet test/mascot_sheet_test.dart`, que gera `docs/loja/combinacoes-claro.png` e `docs/loja/combinacoes-escuro.png`.
