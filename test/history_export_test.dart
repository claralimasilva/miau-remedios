import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:remedios_da_clara/main.dart';

void main() {
  final record = DoseRecord(
    medicationId: 1,
    medicationName: 'Teste; "aspas"',
    amount: '1',
    scheduledTime: '08:00',
    dateKey: '2026-12-14',
    takenAt: DateTime(2026, 12, 14, 8, 5),
  );

  test('CSV keeps BOM, delimiter, quotes, CRLF and taken time', () {
    final bytes = buildHistoryCsv([record]);
    expect(bytes.take(3), [239, 187, 191]);
    expect(
      utf8.decode(bytes),
      '"Data";"Medicamento";"Dose";"Horário previsto";"Horário real";"Status"\r\n'
      '"2026-12-14";"Teste; ""aspas""";"1";"08:00";"08:05";"Tomada"',
    );
  });

  test('empty CSV contains only the header', () {
    final text = utf8.decode(buildHistoryCsv([]));
    expect(text, isNot(contains('\r\n')));
    expect(text, contains('"Status"'));
  });

  test('PDF builds without a mounted screen or sharing plugin', () async {
    final bytes = await buildHistoryPdf(
      history: [record],
      medications: [],
      now: DateTime(2026, 12, 15, 10),
      reportDays: 7,
    );
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length, greaterThan(1000));
  });
}
