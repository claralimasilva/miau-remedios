# Frequências e lembretes

## Para quem usa o app

Ao cadastrar ou editar um medicamento, escolha **como você toma**:

| Frequência | Como funciona |
|---|---|
| Todos os dias | Os horários escolhidos, todos os dias. |
| Dias da semana | Só nos dias marcados (ex.: seg, qua, sex). |
| A cada N dias | A partir da data de início, a cada N dias. "Semanal" é N = 7. Serve também para troca de adesivo ou aplicação: use o intervalo da sua prescrição. |
| Uma vez por mês | No mesmo dia do mês da data de início. Se o mês não tiver esse dia (ex.: 31 em fevereiro), a dose cai no último dia do mês. |
| Cartela (ciclo com pausa) | Dias de uso seguidos de dias de pausa (ex.: 21 + 7). Você informa se toma comprimido na pausa. O app mostra em que dia da cartela você está e quando começa a próxima. |
| Intervalo contínuo | Duração fixa entre ocorrências, a partir de uma âncora; não vira horário civil diário ao mudar de fuso. |
| Uso eventual | Sem lembretes. Registre cada uso quando acontecer pelo botão "Registrar uso agora" na lista ou em "Histórico". |

Todas as frequências aceitam **início** e **término** opcional. Antes de salvar, o cadastro mostra uma **prévia das próximas doses**.

O app **nunca deduz** dose, frequência ou orientação pelo tipo de medicamento: tudo vem do que você informa.

### Editar não muda o passado

Ao alterar a frequência ou os horários, a mudança vale **a partir de hoje**. Os dias anteriores continuam com as regras que estavam valendo, então o histórico, os relatórios e a adesão não são reinterpretados. Salvar sem alterar nada não cria uma nova versão.

### Pausas, dias sem dose e uso eventual

- Dias sem dose prevista e pausas da cartela **não geram dose esquecida** e **não contam contra a adesão**.
- Na pausa com comprimido (ex.: placebo), os lembretes continuam, mas esses dias também não entram na adesão.
- O uso eventual não tem alarmes, não entra na adesão e **não rende moedas** (senão as moedas ficariam ilimitadas).

### Estoque

A duração estimada usa a média de doses por dia da frequência (ex.: semanal = 1/7 por dia). Para uso eventual, não há estimativa.

## Lembretes no aparelho

- Os horários civis seguem o **fuso do aparelho**. Em intervalos contínuos, os instantes são identificados em UTC: a duração entre doses é preservada e o horário local exibido pode mudar.
- Os quatro modos de áudio, teste de som e controles do despertador estão descritos em [Despertador e adiamentos](batch-2-despertador.md).
- **Diário sem término:** um alarme repetido por horário, que continua funcionando mesmo se o app não for aberto por muito tempo.
- **Demais frequências** (e diário com término): o app agenda alarmes individuais para os **próximos 14 dias** (janela móvel). A janela é renovada:
  - ao abrir o app;
  - uma vez por dia em segundo plano;
  - depois de reiniciar o aparelho, atualizar o app ou mudar data, hora ou fuso.
- Na véspera do fim da janela, aparece o aviso **"Abra o Miau Remédios para manter os próximos lembretes agendados"**.
  - **Se o app ficar fechado além da janela** e o fabricante do aparelho bloquear a renovação em segundo plano, os lembretes dessas frequências param depois desse aviso, até o app ser aberto. Os diários sem término continuam.
  - **Depois de reiniciar o aparelho**, os alarmes são recriados automaticamente (receptor de inicialização). Em aparelhos que bloqueiam apps em segundo plano, abra o app uma vez após reiniciar.
- **Limite do Android:** são no máximo 500 alarmes por app. O Miau Remédios usa até 400, nesta ordem de prioridade:
  1. horários principais;
  2. lembretes de +1h, +6h e +24h das doses mais próximas.

  Se não couber, a janela encolhe (até 2 dias). Se ainda assim faltar espaço, a tela inicial mostra quantos lembretes não puderam ser agendados. **Nada é descartado em silêncio.**

## Privacidade na tela bloqueada

Todas as notificações usam visibilidade **privada** e título genérico ("Miau Remédios · Hora do remédio"). Com o Android configurado para ocultar conteúdo sensível na tela bloqueada, aparece só o nome do app. O nome do medicamento fica no corpo da notificação e só aparece com o aparelho desbloqueado. Exceção: se você escolher "mostrar todo o conteúdo" nas configurações do Android, o sistema exibe a notificação inteira. Os dados internos da notificação guardam só identificadores, nunca o nome.

## Para desenvolvimento

- **Fonte única da agenda:** `lib/medication_schedule.dart` (`MedicationSchedule`, `ScheduleVersion`, `ScheduleHistory`). Datas são civis (UTC sem hora), imunes a horário de verão.
- **Alarmes:** `lib/notifications/alarm_planner.dart` é puro e testável. `NotificationService.reconcile` aplica o plano por diferença:
  - agenda o que falta antes de cancelar o obsoleto;
  - não usa `cancelAll`;
  - mantém adiamentos válidos;
  - faz no máximo uma execução por vez.
- **IDs estáveis por ocorrência** (`medicationId|data|hora`), em faixas separadas:
  - diários repetidos: 1 a 199.999.999;
  - adiamentos: 200M a 399.999.999;
  - ocorrências: 400M a 899.999.999;
  - aviso de janela: 900.000.001;
  - lembretes: a partir de 1B.
- **Widget:** o Flutter grava `widget_occurrences_v1` (7 dias de doses já calculadas e os IDs a cancelar). O Kotlin só lê esses dados, nunca calcula agenda.
- **Segundo plano:** `AlarmReconcileReceiver.kt` sobe um `FlutterEngine` sem interface no ponto de entrada Dart `miauBackgroundReconcile`.
- **Backup:** `schemaVersion` 3 exige clientes que entendem intervalos contínuos e guarda `schedules` em cada medicamento. Versões 1 e 2 continuam importáveis; a versão 1 é restaurada como agenda diária. A Conta Miau lê snapshots 2/3, mas grava somente 3. Clientes antigos rejeitam snapshots 3 e não devem sincronizar após a atualização. O formato não altera o consentimento de backup de saúde nem migra os IDs legados de doses.


### Identidade e orçamento de alarmes

- Agendas contínuas usam `occurrenceUtc` (milissegundos desde epoch UTC), combinado com o ID do medicamento, em vez de data e hora civil. Agendas fixas continuam com a chave civil. Dois instantes na hora repetida do horário de verão são doses distintas. O histórico antigo sem instante permanece com sua chave original, pois não há fuso histórico comprovado; não é migrado por adivinhação. Revise os registros antigos antes de confirmar novamente uma dose correspondente.
- O planejador compartilha 400 posições do plugin entre todos os medicamentos, adiamentos, notificações de teste e avisos. Reserva conservadora de 100 para alarmes nativos e variações do Android, mais 16 vagas livres dentro das 400 para novos adiamentos e testes. Colisões de identificadores não substituem silenciosamente outro adiamento. A janela de 14 dias pode encolher até 2; se não couber, a cobertura termina na primeira ocorrência não agendada e o app avisa. Não é garantia de renovação em todos os aparelhos. Em saturação, nenhum novo adiamento é confirmado silenciosamente; um lembrete alternativo é necessário.
- A validação do limite e dos identificadores no Android real (inclusive DST e troca de fuso com app fechado) continua necessária. Chamadas de isolates diferentes e limites de fabricantes não são uma transação atômica do sistema operacional.
