part of '../main.dart';

/// Exports the full history in the existing semicolon-separated UTF-8 format.
Uint8List buildHistoryCsv(Iterable<DoseRecord> history) {
  String quote(String value) => '"${value.replaceAll('"', '""')}"';
  final timeFormat = DateFormat('HH:mm');
  final buffer = StringBuffer('\uFEFF');
  void row(List<String> values) => buffer.write(values.map(quote).join(';'));
  row([
    'Data',
    'Medicamento',
    'Dose',
    'Horário previsto',
    'Horário real',
    'Status',
  ]);
  for (final record in history) {
    buffer.write('\r\n');
    row([
      record.dateKey,
      record.medicationName,
      record.amount,
      record.isAdHoc ? 'Avulsa' : record.scheduledTime,
      record.takenAt == null ? '' : timeFormat.format(record.takenAt!),
      record.isAdHoc
          ? 'Avulsa'
          : record.status == 'taken'
              ? 'Tomada'
              : record.status == 'skipped'
                  ? 'Pulada'
                  : 'Esquecida',
    ]);
  }
  return Uint8List.fromList(utf8.encode(buffer.toString()));
}

Future<Uint8List> buildHistoryPdf({
  required List<DoseRecord> history,
  required List<Medication> medications,
  required DateTime now,
  required int reportDays,
}) async {
  final document = pw.Document();
  final today = DateTime(now.year, now.month, now.day);
  final reportStart = today.subtract(Duration(days: reportDays - 1));
  final startKey = doseDateKey(reportStart);
  final endKey = doseDateKey(today);
  final normalizedHistory = deduplicateDoseRecords(history);
  final periodRecords = normalizedHistory
      .where((record) =>
          record.dateKey.compareTo(startKey) >= 0 &&
          record.dateKey.compareTo(endKey) <= 0)
      .toList()
    ..sort((a, b) {
      final dateOrder = b.dateKey.compareTo(a.dateKey);
      if (dateOrder != 0) return dateOrder;
      return a.scheduledTime.compareTo(b.scheduledTime);
    });

  final adherenceLookup = DoseAdherenceLookup(medications);
  final takenRecords = <DoseRecord>[];
  var skipped = 0, missed = 0, total = 0, countedTaken = 0, adHocCount = 0;
  for (final record in periodRecords) {
    if (record.isAdHoc) {
      adHocCount++;
      takenRecords.add(record);
      continue;
    }
    final counts = adherenceLookup.counts(record);
    if (counts) total++;
    switch (record.status) {
      case 'taken':
        takenRecords.add(record);
        if (counts) countedTaken++;
      case 'skipped':
        skipped++;
      case 'missed':
        missed++;
    }
  }
  final taken = takenRecords.length;
  final adherence = total == 0 ? 0.0 : countedTaken / total * 100;
  final suggestions = buildDoseTimeSuggestions(
    medications: medications,
    records: takenRecords,
  );

  const blush = pdf.PdfColor.fromInt(0xFFFFF3F7);
  const deepPink = pdf.PdfColor.fromInt(0xFFAD356B);
  const ink = pdf.PdfColor.fromInt(0xFF34232D);
  const muted = pdf.PdfColor.fromInt(0xFF927985);
  const white = pdf.PdfColor.fromInt(0xFFFFFFFF);
  const softPink = pdf.PdfColor.fromInt(0xFFF8D7E5);
  const borderRose = pdf.PdfColor.fromInt(0xFFF1D1DE);
  const paleGreen = pdf.PdfColor.fromInt(0xFFEAF5EE);
  const green = pdf.PdfColor.fromInt(0xFF397A55);
  const paleAmber = pdf.PdfColor.fromInt(0xFFFFF3DB);
  const amber = pdf.PdfColor.fromInt(0xFF93631C);
  const paleRed = pdf.PdfColor.fromInt(0xFFFFE9E9);
  const red = pdf.PdfColor.fromInt(0xFFAC4545);

  pw.Widget metricCard(String label, String value, String detail,
      pdf.PdfColor background, pdf.PdfColor accent) {
    return pw.Expanded(
      child: pw.Container(
        constraints: const pw.BoxConstraints(minHeight: 76),
        padding: const pw.EdgeInsets.all(10),
        decoration: pw.BoxDecoration(
          color: background,
          borderRadius: pw.BorderRadius.circular(13),
          border: pw.Border.all(color: borderRose, width: 0.6),
        ),
        child: pw.Column(
          mainAxisSize: pw.MainAxisSize.min,
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(label,
                style: pw.TextStyle(
                  color: muted,
                  fontSize: 7,
                  fontWeight: pw.FontWeight.bold,
                )),
            pw.SizedBox(height: 5),
            pw.Text(value,
                style: pw.TextStyle(
                  color: accent,
                  fontSize: 19,
                  fontWeight: pw.FontWeight.bold,
                )),
            pw.SizedBox(height: 3),
            pw.Text(detail,
                style: const pw.TextStyle(color: muted, fontSize: 6.5)),
          ],
        ),
      ),
    );
  }

  pw.Widget sectionTitle(String title, String subtitle) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 8),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(title,
                style: pw.TextStyle(
                  color: deepPink,
                  fontSize: 12,
                  fontWeight: pw.FontWeight.bold,
                )),
            pw.SizedBox(height: 2),
            pw.Text(subtitle,
                style: const pw.TextStyle(color: muted, fontSize: 7.5)),
          ],
        ),
      );

  final dateFormat = DateFormat('dd/MM/yy');
  final timeFormat = DateFormat('HH:mm');
  final formattedDates = <String, String>{};
  final historyRows = periodRecords.map((record) {
    final dateLabel = formattedDates.putIfAbsent(record.dateKey, () {
      final date = DateTime.tryParse(record.dateKey);
      return date == null ? record.dateKey : dateFormat.format(date);
    });
    final status = record.isAdHoc
        ? 'Avulsa'
        : switch (record.status) {
            'taken' => 'Tomada',
            'skipped' => 'Pulada',
            'missed' => 'Esquecida',
            _ => 'Sem confirmação',
          };
    final medDetails = <String>[
      record.medicationName,
      if (record.isAdHoc && (record.reason?.trim().isNotEmpty ?? false))
        'Motivo: ${record.reason!.trim()}',
      if (record.isAdHoc && (record.note?.trim().isNotEmpty ?? false))
        'Obs.: ${record.note!.trim()}',
    ].join('\n');
    return [
      dateLabel,
      medDetails,
      record.amount.isEmpty ? '-' : record.amount,
      record.isAdHoc ? 'Avulsa' : record.scheduledTime,
      record.takenAt == null ? '-' : timeFormat.format(record.takenAt!),
      status,
    ];
  }).toList();

  document.addPage(pw.MultiPage(
    pageFormat: pdf.PdfPageFormat.a4,
    margin: const pw.EdgeInsets.fromLTRB(32, 34, 32, 42),
    theme: pw.ThemeData.withFont(
      base: pw.Font.helvetica(),
      bold: pw.Font.helveticaBold(),
    ),
    header: (context) => pw.Container(
      padding: const pw.EdgeInsets.only(bottom: 9),
      decoration: const pw.BoxDecoration(
        border: pw.Border(bottom: pw.BorderSide(color: borderRose, width: 0.8)),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text('MIAU REMÉDIOS',
              style: pw.TextStyle(
                color: deepPink,
                fontSize: 9,
                fontWeight: pw.FontWeight.bold,
                letterSpacing: 1.2,
              )),
          pw.Text('RELATÓRIO DE ACOMPANHAMENTO',
              style: const pw.TextStyle(color: muted, fontSize: 7)),
        ],
      ),
    ),
    footer: (context) => pw.Container(
      alignment: pw.Alignment.centerRight,
      padding: const pw.EdgeInsets.only(top: 8),
      decoration: const pw.BoxDecoration(
        border: pw.Border(top: pw.BorderSide(color: borderRose, width: 0.6)),
      ),
      child: pw.Text(
        'Página ${context.pageNumber} de ${context.pagesCount}',
        style: const pw.TextStyle(color: muted, fontSize: 7),
      ),
    ),
    build: (context) => [
      pw.Container(
        width: double.infinity,
        padding: const pw.EdgeInsets.all(19),
        decoration: pw.BoxDecoration(
          color: blush,
          borderRadius: pw.BorderRadius.circular(18),
          border: pw.Border.all(color: borderRose, width: 0.8),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Container(
              padding:
                  const pw.EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: pw.BoxDecoration(
                color: softPink,
                borderRadius: pw.BorderRadius.circular(20),
              ),
              child: pw.Text('RESUMO DE SAÚDE',
                  style: pw.TextStyle(
                    color: deepPink,
                    fontSize: 7,
                    fontWeight: pw.FontWeight.bold,
                    letterSpacing: 0.8,
                  )),
            ),
            pw.SizedBox(height: 10),
            pw.Text('Seu tratamento, em perspectiva',
                style: pw.TextStyle(
                    color: ink, fontSize: 19, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 5),
            pw.Text(
              '${DateFormat('dd/MM/yyyy').format(reportStart)} a ${DateFormat('dd/MM/yyyy').format(today)}  |  $reportDays dias',
              style: const pw.TextStyle(color: muted, fontSize: 8),
            ),
            pw.SizedBox(height: 4),
            pw.Text(
              'Gerado em ${DateFormat('dd/MM/yyyy às HH:mm').format(now)}',
              style: const pw.TextStyle(color: muted, fontSize: 7.5),
            ),
          ],
        ),
      ),
      pw.SizedBox(height: 15),
      sectionTitle('Visão geral',
          'Resumo dos registros encontrados no período selecionado'),
      // MultiPage measures children without a bounded height. Stretching
      // this row would propagate an infinite height to all metric cards.
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          metricCard('ADESÃO REGISTRADA', '${adherence.toStringAsFixed(0)}%',
              '$taken de $total doses', blush, deepPink),
          pw.SizedBox(width: 7),
          metricCard(
              'TOMADAS', '$taken', 'Doses confirmadas', paleGreen, green),
          pw.SizedBox(width: 7),
          metricCard(
              'PULADAS', '$skipped', 'Marcadas como puladas', paleAmber, amber),
          pw.SizedBox(width: 7),
          metricCard('ESQUECIDAS', '$missed', 'Marcadas como esquecidas',
              paleRed, red),
        ],
      ),
      pw.SizedBox(height: 8),
      pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: pw.BoxDecoration(
          color: white,
          borderRadius: pw.BorderRadius.circular(11),
          border: pw.Border.all(color: borderRose, width: 0.7),
        ),
        child: pw.Row(children: [
          pw.Expanded(
              child: pw.Text(
                  adHocCount > 0
                      ? 'Total de doses com registro (fora $adHocCount avulsa(s))'
                      : 'Total de doses com registro',
                  style: const pw.TextStyle(color: muted, fontSize: 8))),
          pw.Text('$total',
              style: pw.TextStyle(
                color: ink,
                fontSize: 11,
                fontWeight: pw.FontWeight.bold,
              )),
        ]),
      ),
      pw.SizedBox(height: 17),
      sectionTitle('Medicamentos cadastrados',
          'Posologia e informações registradas no aplicativo'),
      if (medications.isEmpty)
        pw.Text('Nenhum medicamento cadastrado.',
            style: const pw.TextStyle(color: muted, fontSize: 9))
      else
        ...medications.map((medication) => pw.Container(
              margin: const pw.EdgeInsets.only(bottom: 7),
              padding: const pw.EdgeInsets.all(11),
              decoration: pw.BoxDecoration(
                color: white,
                borderRadius: pw.BorderRadius.circular(13),
                border: pw.Border.all(color: borderRose, width: 0.7),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(medication.name,
                      style: pw.TextStyle(
                        color: deepPink,
                        fontSize: 9,
                        fontWeight: pw.FontWeight.bold,
                      )),
                  pw.SizedBox(height: 5),
                  pw.Wrap(spacing: 5, runSpacing: 4, children: [
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(
                          horizontal: 7, vertical: 4),
                      decoration: pw.BoxDecoration(
                          color: blush,
                          borderRadius: pw.BorderRadius.circular(8)),
                      child: pw.Text('Dose: ${medication.amount}',
                          style: const pw.TextStyle(color: ink, fontSize: 7.5)),
                    ),
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(
                          horizontal: 7, vertical: 4),
                      decoration: pw.BoxDecoration(
                          color: blush,
                          borderRadius: pw.BorderRadius.circular(8)),
                      child: pw.Text(
                          medication.isContinuous
                              ? 'Intervalo contínuo: ${medication.currentVersion.intervalMinutes} min'
                              : 'Horários: ${medication.times.join(' / ')}',
                          style: const pw.TextStyle(color: ink, fontSize: 7.5)),
                    ),
                    if (medication.stockRemaining != null)
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(
                            horizontal: 7, vertical: 4),
                        decoration: pw.BoxDecoration(
                            color: blush,
                            borderRadius: pw.BorderRadius.circular(8)),
                        child: pw.Text(
                            'Estoque: ${formatQuantity(medication.stockRemaining!)} ${medication.stockUnit}',
                            style:
                                const pw.TextStyle(color: ink, fontSize: 7.5)),
                      ),
                  ]),
                  if (medication.note.trim().isNotEmpty) ...[
                    pw.SizedBox(height: 6),
                    pw.Text('Observações: ${medication.note}',
                        style: const pw.TextStyle(color: muted, fontSize: 7.5)),
                  ],
                ],
              ),
            )),
      if (suggestions.isNotEmpty) ...[
        pw.SizedBox(height: 9),
        sectionTitle('Padrões de horário observados',
            'Médias calculadas a partir de pelo menos 3 doses tomadas e registradas'),
        ...suggestions.map((suggestion) => pw.Container(
              margin: const pw.EdgeInsets.only(bottom: 6),
              padding: const pw.EdgeInsets.all(10),
              decoration: pw.BoxDecoration(
                color: blush,
                borderRadius: pw.BorderRadius.circular(12),
                border: pw.Border.all(color: borderRose, width: 0.7),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(suggestion.medication.name,
                      style: pw.TextStyle(
                        color: deepPink,
                        fontSize: 8.5,
                        fontWeight: pw.FontWeight.bold,
                      )),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    'Programado: ${suggestion.scheduledTime}  |  Média registrada: ${suggestion.averageTakenTime}',
                    style: const pw.TextStyle(color: ink, fontSize: 7.5),
                  ),
                  pw.Text('${suggestion.sampleCount} registros considerados',
                      style: const pw.TextStyle(color: muted, fontSize: 7)),
                  if (suggestion.conflictsWithExistingTime)
                    pw.Text('A média coincide com outro horário já cadastrado.',
                        style: const pw.TextStyle(color: amber, fontSize: 7)),
                ],
              ),
            )),
      ],
      pw.SizedBox(height: 15),
      sectionTitle('Histórico de doses',
          'Data, dose prevista, horário registrado e situação'),
      if (historyRows.isEmpty)
        pw.Container(
          padding: const pw.EdgeInsets.all(14),
          decoration: pw.BoxDecoration(
              color: blush, borderRadius: pw.BorderRadius.circular(12)),
          child: pw.Text('Não há doses registradas neste período.',
              style: const pw.TextStyle(color: muted, fontSize: 9)),
        )
      else
        pw.Table(
          border: pw.TableBorder(
            horizontalInside:
                const pw.BorderSide(color: borderRose, width: 0.45),
            bottom: const pw.BorderSide(color: borderRose, width: 0.7),
          ),
          columnWidths: const {
            0: pw.FlexColumnWidth(1.05),
            1: pw.FlexColumnWidth(1.8),
            2: pw.FlexColumnWidth(1.25),
            3: pw.FlexColumnWidth(0.72),
            4: pw.FlexColumnWidth(0.72),
            5: pw.FlexColumnWidth(0.9),
          },
          children: [
            pw.TableRow(
              decoration: const pw.BoxDecoration(color: softPink),
              children:
                  ['DATA', 'MEDICAMENTO', 'DOSE', 'PREV.', 'REAL', 'STATUS']
                      .map((label) => pw.Padding(
                            padding: const pw.EdgeInsets.symmetric(
                                horizontal: 4, vertical: 8),
                            child: pw.Text(label,
                                style: pw.TextStyle(
                                  color: deepPink,
                                  fontSize: 6.5,
                                  fontWeight: pw.FontWeight.bold,
                                )),
                          ))
                      .toList(),
            ),
            ...historyRows.asMap().entries.map((entry) => pw.TableRow(
                  decoration:
                      pw.BoxDecoration(color: entry.key.isEven ? white : blush),
                  children: entry.value
                      .map((value) => pw.Padding(
                            padding: const pw.EdgeInsets.symmetric(
                                horizontal: 4, vertical: 7),
                            child: pw.Text(value,
                                style: const pw.TextStyle(
                                    color: ink, fontSize: 7)),
                          ))
                      .toList(),
                )),
          ],
        ),
      pw.SizedBox(height: 15),
      pw.Container(
        padding: const pw.EdgeInsets.all(11),
        decoration: pw.BoxDecoration(
          color: blush,
          borderRadius: pw.BorderRadius.circular(12),
          border: pw.Border.all(color: borderRose, width: 0.6),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text('Nota importante',
                style: pw.TextStyle(
                  color: deepPink,
                  fontSize: 8,
                  fontWeight: pw.FontWeight.bold,
                )),
            pw.SizedBox(height: 4),
            pw.Text(
              'Este documento reúne informações registradas pelo usuário no Miau Remédios. Não substitui receita, prontuário ou avaliação profissional. A porcentagem considera apenas doses com registro no período; doses sem registro não são classificadas automaticamente como esquecidas.',
              style:
                  const pw.TextStyle(color: muted, fontSize: 7, lineSpacing: 2),
            ),
          ],
        ),
      ),
    ],
  ));

  return document.save();
}
