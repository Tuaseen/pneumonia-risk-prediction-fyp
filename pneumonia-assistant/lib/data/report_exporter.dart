import 'dart:convert';
import 'dart:typed_data';

import '../domain/models.dart';
import 'report_exporter_stub.dart'
    if (dart.library.html) 'report_exporter_web.dart' as platform_saver;

/// Builds a compact, doctor-style A4 PDF clinical summary for [assessment]
/// containing only the key clinical information, then triggers download.
Future<bool> downloadClinicalReportPdf(Assessment assessment, Profile? profile) {
  final bytes = buildClinicalReportPdfBytes(assessment, profile);
  final ts = assessment.at.toIso8601String().split('.').first.replaceAll(':', '-');
  return platform_saver.savePdfBytes('pneumonia_report_$ts.pdf', bytes);
}

class _PdfLine {
  final String text;
  final bool bold;
  final double size;
  final double gapBefore;

  const _PdfLine(this.text, {this.bold = false, this.size = 10.5, this.gapBefore = 0});
}

String _asciiSafe(String s) {
  return s
      .replaceAll('₂', '2')
      .replaceAll('°', ' deg ')
      .replaceAll('×', 'x')
      .replaceAll('⁹', '^9')
      .replaceAll('—', '-')
      .replaceAll('–', '-')
      .replaceAll('•', '*')
      .replaceAll('’', "'")
      .replaceAll('“', '"')
      .replaceAll('”', '"')
      .replaceAll(RegExp(r'[^\x20-\x7E]'), ' ');
}

List<String> _wrapText(String text, int maxChars) {
  final words = _asciiSafe(text).split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return [''];
  final lines = <String>[];
  var current = words.first;
  for (var i = 1; i < words.length; i++) {
    if (current.length + 1 + words[i].length <= maxChars) {
      current = '$current ${words[i]}';
    } else {
      lines.add(current);
      current = words[i];
    }
  }
  lines.add(current);
  return lines;
}

String _pdfEscape(String s) =>
    s.replaceAll('\\', '\\\\').replaceAll('(', '\\(').replaceAll(')', '\\)');

Uint8List buildClinicalReportPdfBytes(Assessment assessment, Profile? profile) {
  final patientName = (profile?.name.trim().isNotEmpty == true) ? profile!.name.trim() : 'Patient';
  final ageText = profile?.age != null ? '${profile!.age} years' : 'Not recorded';
  final sexText = profile?.sex == 'female' ? 'Female' : 'Male';
  final activeConditions = (profile?.conditions ?? {})
      .entries
      .where((e) => e.value == 1)
      .map((e) => conditionLabels[e.key] ?? e.key)
      .toList();

  final scorePct = ((assessment.displayScore ?? 0) * 100).toStringAsFixed(1);
  final s1Pct = assessment.riskScoreStage1 != null
      ? '${(assessment.riskScoreStage1! * 100).toStringAsFixed(1)}%'
      : 'N/A';
  final s2Pct = assessment.riskScoreStage2 != null
      ? '${(assessment.riskScoreStage2! * 100).toStringAsFixed(1)}%'
      : 'Not run';

  final lines = <_PdfLine>[
    const _PdfLine('Pneumonia Assistant - Clinical Risk Summary', bold: true, size: 16),
    _PdfLine('Patient: $patientName   |   Age: $ageText   |   Sex: $sexText', size: 10.5, gapBefore: 4),
    _PdfLine('Assessed: ${assessment.at.toLocal().toString().split('.').first}', size: 10),
    const _PdfLine('--------------------------------------------------------------------------------', size: 9, gapBefore: 4),
    const _PdfLine('RISK ASSESSMENT', bold: true, size: 12, gapBefore: 8),
    _PdfLine('Risk Band: ${assessment.band.label}   (Stage ${assessment.stage} Multi-Modal Model)', bold: true, size: 11, gapBefore: 2),
    _PdfLine('Primary Risk Score: $scorePct%   |   Stage 1: $s1Pct   |   Stage 2 (Model V2): $s2Pct', size: 10.5, gapBefore: 2),
  ];

  for (final alert in assessment.alerts) {
    lines.add(_PdfLine('CRITICAL ALERT: ${alert.message}', bold: true, size: 10.5, gapBefore: 4));
  }

  lines.add(const _PdfLine('CLINICAL SUMMARY & RECOMMENDATION', bold: true, size: 12, gapBefore: 10));
  for (final w in _wrapText(assessment.plainLanguageSummary, 84)) {
    lines.add(_PdfLine(w, size: 10.5));
  }
  if ((assessment.recommendation ?? '').trim().isNotEmpty) {
    for (final w in _wrapText('Next Step: ${assessment.recommendation!}', 84)) {
      lines.add(_PdfLine(w, size: 10.5, gapBefore: 2));
    }
  }

  lines.add(const _PdfLine('RECORDED VITALS', bold: true, size: 12, gapBefore: 10));
  final v = assessment.vitals;
  final vitalParts = <String>[
    if (v['spo2'] != null) 'SpO2: ${v['spo2']!.toStringAsFixed(0)}%',
    if (v['temperature'] != null) 'Temp: ${v['temperature']!.toStringAsFixed(1)} F',
    if (v['respiratory_rate'] != null) 'Breathing Rate: ${v['respiratory_rate']!.toStringAsFixed(0)} /min',
    if (v['heart_rate'] != null) 'Heart Rate: ${v['heart_rate']!.toStringAsFixed(0)} bpm',
    if (v['sbp'] != null) 'Systolic BP: ${v['sbp']!.toStringAsFixed(0)} mmHg',
  ];
  if (vitalParts.isEmpty) {
    lines.add(const _PdfLine('No vital readings attached to this check-in.', size: 10.5));
  } else {
    for (final w in _wrapText(vitalParts.join('   |   '), 84)) {
      lines.add(_PdfLine(w, size: 10.5));
    }
  }

  lines.add(const _PdfLine('LABORATORY BIOMARKERS', bold: true, size: 12, gapBefore: 10));
  final l = assessment.labs;
  final labParts = <String>[
    if (l?.wbc != null) 'WBC: ${l!.wbc!.toStringAsFixed(1)} x10^9/L',
    if (l?.neutrophils != null) 'Neutrophils: ${l!.neutrophils!.toStringAsFixed(1)}%',
    if (l?.lymphocytes != null) 'Lymphocytes: ${l!.lymphocytes!.toStringAsFixed(1)}%',
    if (l?.crp != null) 'CRP: ${l!.crp!.toStringAsFixed(1)} mg/L',
  ];
  if (labParts.isEmpty) {
    lines.add(const _PdfLine('No lab results entered (Model V2 handled missing labs natively).', size: 10.5));
  } else {
    for (final w in _wrapText(labParts.join('   |   '), 84)) {
      lines.add(_PdfLine(w, size: 10.5));
    }
  }

  lines.add(const _PdfLine('REPORTED SYMPTOMS & CONDITIONS', bold: true, size: 12, gapBefore: 10));
  String yn(String k) => assessment.symptoms[k] == 1 ? 'Yes' : 'No';
  lines.add(_PdfLine(
    'Shortness of breath: ${yn('respiratory_distress')}  |  Cough: ${yn('cough')}  |  Fever: ${yn('fever')}  |  Weakness: ${yn('weakness')}',
    size: 10.5,
  ));
  lines.add(_PdfLine(
    'Pre-existing conditions: ${activeConditions.isEmpty ? 'None reported' : activeConditions.join(', ')}',
    size: 10.5,
    gapBefore: 2,
  ));

  lines.add(const _PdfLine('--------------------------------------------------------------------------------', size: 9, gapBefore: 12));
  lines.add(const _PdfLine(
    'Note: Decision support screening aid only. This report is not a medical diagnosis.',
    size: 9.5,
    gapBefore: 2,
  ));

  // Render content stream on A4 (595 x 842 pt)
  final sb = StringBuffer();
  double y = 795;
  for (final line in lines) {
    y -= line.gapBefore;
    if (y < 45) break;
    final font = line.bold ? 'F2' : 'F1';
    final safe = _pdfEscape(_asciiSafe(line.text));
    sb.writeln('BT /$font ${line.size.toStringAsFixed(1)} Tf 48 ${y.toStringAsFixed(1)} Td ($safe) Tj ET');
    y -= (line.size + 4.5);
  }
  final streamStr = sb.toString();
  final streamBytes = utf8.encode(streamStr);

  // Assemble minimal valid PDF 1.4
  final objects = <String>[
    '1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n',
    '2 0 obj\n<< /Type /Pages /Kids [3 0 R] /Count 1 >>\nendobj\n',
    '3 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Resources << /Font << /F1 4 0 R /F2 5 0 R >> >> /Contents 6 0 R >>\nendobj\n',
    '4 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>\nendobj\n',
    '5 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold >>\nendobj\n',
    '6 0 obj\n<< /Length ${streamBytes.length} >>\nstream\n$streamStr\nendstream\nendobj\n',
  ];

  final out = BytesBuilder();
  out.add(utf8.encode('%PDF-1.4\n'));
  final offsets = <int>[0];
  for (final obj in objects) {
    offsets.add(out.length);
    out.add(utf8.encode(obj));
  }
  final xrefPos = out.length;
  out.add(utf8.encode('xref\n0 ${objects.length + 1}\n'));
  out.add(utf8.encode('0000000000 65535 f \n'));
  for (var i = 1; i <= objects.length; i++) {
    out.add(utf8.encode('${offsets[i].toString().padLeft(10, '0')} 00000 n \n'));
  }
  out.add(utf8.encode('trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>\nstartxref\n$xrefPos\n%%EOF\n'));
  return out.toBytes();
}
