/// Relatório para acompanhamento médico: CSV e PDF com o que a pessoa
/// registrou. Não traz recomendações, doses calculadas nem comparações.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart' as pdf;
import 'package:pdf/widgets.dart' as pw;

import 'pen_catalog.dart';
import 'pen_models.dart';
import 'pen_store.dart';

const penReportDisclaimer =
    'Registro feito pela própria pessoa no Miau Remédios. As doses são as '
    'informadas como prescritas; o aplicativo não calcula, recomenda nem ajusta '
    'doses e não compara canetas. Não substitui avaliação profissional.';

class PenReportData {
  PenReportData({
    required this.pens,
    required this.applications,
    required this.symptoms,
    required this.body,
    required this.generatedAt,
    this.from,
    this.to,
  });

  /// Recorta o diário ao período [from, to] (inclusive, por dia).
  factory PenReportData.fromStore(PenStore store,
      {required DateTime generatedAt, DateTime? from, DateTime? to}) {
    bool inRange(DateTime d) {
      final day = DateTime(d.year, d.month, d.day);
      if (from != null &&
          day.isBefore(DateTime(from.year, from.month, from.day))) {
        return false;
      }
      if (to != null && day.isAfter(DateTime(to.year, to.month, to.day))) {
        return false;
      }
      return true;
    }

    return PenReportData(
      pens: List.of(store.pens),
      applications: store.applications.where((a) => inRange(a.at)).toList(),
      symptoms: store.symptoms.where((s) => inRange(s.at)).toList(),
      body: store.body.where((b) => inRange(b.date)).toList(),
      generatedAt: generatedAt,
      from: from,
      to: to,
    );
  }

  final List<PenSetup> pens;
  final List<PenApplication> applications;
  final List<PenSymptom> symptoms;
  final List<BodyEntry> body;
  final DateTime generatedAt;
  final DateTime? from;
  final DateTime? to;

  PenSetup? pen(int id) => pens.where((p) => p.id == id).firstOrNull;
}

final _day = DateFormat('dd/MM/yyyy');
final _time = DateFormat('HH:mm');

String _num(double? v) =>
    v == null ? '' : v.toStringAsFixed(1).replaceAll('.', ',');

String _period(PenReportData d) => d.from == null && d.to == null
    ? 'Todo o período registrado'
    : '${d.from == null ? 'início' : _day.format(d.from!)} a '
        '${d.to == null ? 'hoje' : _day.format(d.to!)}';

String _stockText(PenSetup p) => p.stock == null
    ? 'não informado'
    : '${formatStockNumber(p.stock!)} ${p.stockUnit.label}';

String _penSource(PenSetup p) {
  final s = p.selection;
  if (s == null) return 'Cadastro personalizado (sem registro conferido)';
  return 'Registro ${s.product.registrationNumber} · apresentação '
      '${s.presentation.registrationCode} · consultado em $penCatalogConsultedOn';
}

Uint8List buildPenReportCsv(PenReportData d) {
  String q(String v) {
    // Evita interpretação de fórmula em planilhas.
    final safe = RegExp(r'^[=+\-@\t\r]').hasMatch(v) ? "'$v" : v;
    return '"${safe.replaceAll('"', '""')}"';
  }

  final b = StringBuffer('\uFEFF');
  void row(List<String> values) => b.write('${values.map(q).join(';')}\r\n');
  row(['Miau Remédios — relatório de canetas']);
  row([
    'Gerado em',
    '${_day.format(d.generatedAt)} ${_time.format(d.generatedAt)}'
  ]);
  row(['Período', _period(d)]);
  row([penReportDisclaimer]);
  row([]);
  row(['CANETAS']);
  row([
    'Nome',
    'Princípio ativo',
    'Apresentação',
    'Fonte',
    'Estoque informado'
  ]);
  for (final p in d.pens) {
    row([p.name, p.ingredient, p.presentation, _penSource(p), _stockText(p)]);
  }
  row([]);
  row(['APLICAÇÕES REALIZADAS']);
  row([
    'Data',
    'Hora',
    'Caneta',
    'Dose prescrita (informada)',
    'Local',
    'Observação'
  ]);
  for (final a in d.applications) {
    row([
      _day.format(a.at),
      _time.format(a.at),
      d.pen(a.penId)?.name ?? 'Caneta removida',
      a.doseLabel,
      a.site.label,
      a.note,
    ]);
  }
  row([]);
  row(['SINTOMAS']);
  row([
    'Data',
    'Hora',
    'Sintoma',
    'Intensidade (1-5)',
    'Descrição',
    'Observação'
  ]);
  for (final s in d.symptoms) {
    row([
      _day.format(s.at),
      _time.format(s.at),
      s.name,
      '${s.intensity}',
      intensityLabels[s.intensity] ?? '',
      s.note,
    ]);
  }
  row([]);
  row(['PESO E MEDIDAS']);
  row([
    'Data',
    'Peso (kg)',
    'Cintura (cm)',
    'Quadril (cm)',
    'Abdômen (cm)',
    'Braço (cm)',
    'Coxa (cm)'
  ]);
  for (final e in d.body) {
    row([
      _day.format(e.date),
      _num(e.weightKg),
      _num(e.waistCm),
      _num(e.hipCm),
      _num(e.abdomenCm),
      _num(e.armCm),
      _num(e.thighCm),
    ]);
  }
  return Uint8List.fromList(utf8.encode(b.toString()));
}

Future<Uint8List> buildPenReportPdf(PenReportData d) async {
  final doc = pw.Document();
  const ink = pdf.PdfColor.fromInt(0xFF34232D);
  const muted = pdf.PdfColor.fromInt(0xFF765C69);
  pw.Widget h(String t) => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 14, bottom: 5),
      child: pw.Text(t,
          style: pw.TextStyle(
              color: ink, fontSize: 13, fontWeight: pw.FontWeight.bold)));
  pw.Widget table(List<String> head, List<List<String>> rows) => rows.isEmpty
      ? pw.Text('Nenhum registro no período.',
          style: const pw.TextStyle(color: muted, fontSize: 9))
      : pw.TableHelper.fromTextArray(
          headers: head,
          data: rows,
          headerStyle:
              pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold),
          cellStyle: const pw.TextStyle(fontSize: 8),
          cellAlignment: pw.Alignment.centerLeft,
          headerDecoration:
              const pw.BoxDecoration(color: pdf.PdfColor.fromInt(0xFFF8D7E5)),
        );

  doc.addPage(pw.MultiPage(
    pageFormat: pdf.PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(30),
    theme: pw.ThemeData.withFont(
        base: pw.Font.helvetica(), bold: pw.Font.helveticaBold()),
    footer: (c) => pw.Text('Página ${c.pageNumber} de ${c.pagesCount}',
        style: const pw.TextStyle(color: muted, fontSize: 8)),
    build: (c) => [
      pw.Text('Relatório de canetas',
          style: pw.TextStyle(
              color: ink, fontSize: 20, fontWeight: pw.FontWeight.bold)),
      pw.Text(
          'Período: ${_period(d)} · gerado em ${_day.format(d.generatedAt)} ${_time.format(d.generatedAt)}',
          style: const pw.TextStyle(color: muted, fontSize: 9)),
      pw.SizedBox(height: 6),
      pw.Text(penReportDisclaimer,
          style: const pw.TextStyle(color: muted, fontSize: 8)),
      h('Canetas'),
      table(
        ['Nome', 'Princípio ativo', 'Apresentação', 'Estoque informado'],
        [
          for (final p in d.pens)
            [p.name, p.ingredient, p.presentation, _stockText(p)]
        ],
      ),
      if (d.pens.any((p) => !p.isCustom))
        pw.Padding(
            padding: const pw.EdgeInsets.only(top: 4),
            child: pw.Text(
                'Fontes: ${[
                  for (final p in d.pens.where((p) => !p.isCustom))
                    '${p.name}: ${_penSource(p)}'
                ].join('; ')}.',
                style: const pw.TextStyle(color: muted, fontSize: 7))),
      h('Aplicações realizadas'),
      table(
        [
          'Data',
          'Hora',
          'Caneta',
          'Dose prescrita (informada)',
          'Local',
          'Obs.'
        ],
        [
          for (final a in d.applications)
            [
              _day.format(a.at),
              _time.format(a.at),
              d.pen(a.penId)?.name ?? 'Caneta removida',
              a.doseLabel,
              a.site.label,
              a.note,
            ]
        ],
      ),
      h('Sintomas'),
      table(
        ['Data', 'Hora', 'Sintoma', 'Intensidade', 'Obs.'],
        [
          for (final s in d.symptoms)
            [
              _day.format(s.at),
              _time.format(s.at),
              s.name,
              '${s.intensity} - ${intensityLabels[s.intensity]}',
              s.note,
            ]
        ],
      ),
      h('Peso e medidas'),
      table(
        ['Data', 'Peso (kg)', 'Cintura', 'Quadril', 'Abdômen', 'Braço', 'Coxa'],
        [
          for (final e in d.body)
            [
              _day.format(e.date),
              _num(e.weightKg),
              _num(e.waistCm),
              _num(e.hipCm),
              _num(e.abdomenCm),
              _num(e.armCm),
              _num(e.thighCm),
            ]
        ],
      ),
      pw.SizedBox(height: 10),
      pw.Text(
          'Este relatório reúne apenas os registros informados pela pessoa; não inclui cálculo de doses nem estimativa farmacocinética (desativada até validação clínica).',
          style: const pw.TextStyle(color: muted, fontSize: 7)),
    ],
  ));
  return doc.save();
}
