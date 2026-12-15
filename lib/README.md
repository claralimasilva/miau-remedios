# Código do Miau Remédios

`main.dart` é uma biblioteca dividida em `part`s, para que cada área possa ser editada isoladamente:

| Arquivo | Conteúdo |
|---|---|
| `main.dart` | Inicialização, tema, telas Início, Histórico e Relatórios, ponto de entrada em segundo plano `miauBackgroundReconcile` |
| `models/medication.dart` | `Medication`, `DoseRecord`, formas de apresentação, sugestões de horário |
| `store/medication_store.dart` | `MedicationStore`: persistência local, registro de doses, backup (`schemaVersion` 2), dados do widget |
| `screens/medication_dialog.dart`, `screens/schedule_editor.dart` | Lista, cadastro e editor de frequência com prévia |
| `notifications/notification_service.dart` | Notificações, adiamento, reconciliação de alarmes por diferença |
| `mascot/` | Mascote, catálogo e loja |
| `app_update_service.dart` | Atualização pelo GitHub Releases |

Bibliotecas independentes, testáveis sem Flutter UI:

- `medication_schedule.dart`: regras de calendário e versões de agenda. É a fonte única da agenda.
- `notifications/alarm_planner.dart`: plano de alarmes com orçamento, janela móvel e IDs estáveis.
- `notifications/timezone.dart`: fuso do aparelho.
- `miau_account.dart`, `miau_http.dart`, `health_*.dart`: Conta Miau, cifragem, sincronização e consentimento. O envio de dados de saúde fica bloqueado em release.

O widget Android (`MedicationWidgetProvider.kt`) só lê `widget_occurrences_v1`, gravado pelo app. Ele nunca calcula a agenda.
