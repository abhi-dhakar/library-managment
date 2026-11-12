import 'dart:convert';
import 'dart:typed_data';

import 'report_document.dart';

class ReportExporter {
  const ReportExporter._();

  static Uint8List csv(ReportDocument report) {
    final rows = <List<String>>[
      [report.title],
      ['Period', report.periodLabel],
      if (report.summary.isNotEmpty) ['Summary', report.summary],
      const <String>[],
      report.columns,
      ...report.rows,
    ];
    final text = rows.map((row) => row.map(_csvCell).join(',')).join('\r\n');
    // UTF-8 BOM helps spreadsheet apps recognize names and notes correctly.
    return Uint8List.fromList([0xef, 0xbb, 0xbf, ...utf8.encode(text)]);
  }

  static String _csvCell(String value) {
    final safe = RegExp(r'^[\s]*[=+@-]').hasMatch(value) ? "'$value" : value;
    return '"${safe.replaceAll('"', '""')}"';
  }

  /// Writes a small, dependency-free PDF with Helvetica text. Non-ASCII glyphs
  /// are replaced so arbitrary student notes cannot corrupt a PDF stream.
  static Uint8List pdf(ReportDocument report) {
    final lines = <String>[
      report.title,
      'Period: ${report.periodLabel}',
      if (report.summary.isNotEmpty) report.summary,
      '',
      report.columns.join(' | '),
      '-' * 72,
      for (final row in report.rows) row.join(' | '),
    ].expand(_wrap).toList();
    const linesPerPage = 54;
    final pageCount = (lines.length / linesPerPage).ceil().clamp(1, 9999).toInt();
    final fontId = 3 + pageCount;
    final objects = <String>[];
    objects.add('<< /Type /Catalog /Pages 2 0 R >>');
    final kids = List.generate(pageCount, (index) => '${3 + index} 0 R').join(' ');
    objects.add('<< /Type /Pages /Kids [$kids] /Count $pageCount >>');
    for (var page = 0; page < pageCount; page++) {
      final pageId = 3 + page;
      final streamId = 4 + pageCount + page;
      objects.add('<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] '
          '/Resources << /Font << /F1 $fontId 0 R >> >> /Contents $streamId 0 R >>');
    }
    objects.add('<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>');
    for (var page = 0; page < pageCount; page++) {
      final pageLines = lines.skip(page * linesPerPage).take(linesPerPage);
      final content = StringBuffer('BT\n/F1 9 Tf\n42 800 Td\n12 TL\n');
      for (final line in pageLines) {
        content.write('(${_pdfEscape(line)}) Tj\nT*\n');
      }
      content.write('ET\n');
      final stream = content.toString();
      objects.add('<< /Length ${ascii.encode(stream).length} >>\nstream\n$stream\nendstream');
    }

    final output = StringBuffer('%PDF-1.4\n');
    var byteLength = ascii.encode('%PDF-1.4\n').length;
    final offsets = <int>[0];
    for (var i = 0; i < objects.length; i++) {
      offsets.add(byteLength);
      final object = '${i + 1} 0 obj\n${objects[i]}\nendobj\n';
      output.write(object);
      byteLength += ascii.encode(object).length;
    }
    final xrefOffset = byteLength;
    output.write('xref\n0 ${objects.length + 1}\n');
    output.write('0000000000 65535 f \n');
    for (final offset in offsets.skip(1)) {
      output.write('${offset.toString().padLeft(10, '0')} 00000 n \n');
    }
    output.write('trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>\n');
    output.write('startxref\n$xrefOffset\n%%EOF\n');
    return Uint8List.fromList(ascii.encode(output.toString()));
  }

  static Iterable<String> _wrap(String value) sync* {
    final asciiValue = value.runes.map((rune) => rune >= 32 && rune <= 126 ? String.fromCharCode(rune) : '?').join();
    const width = 92;
    if (asciiValue.isEmpty) { yield ''; return; }
    for (var start = 0; start < asciiValue.length; start += width) {
      yield asciiValue.substring(start, (start + width).clamp(0, asciiValue.length).toInt());
    }
  }

  static String _pdfEscape(String value) => value
      .replaceAll('\\', '\\\\')
      .replaceAll('(', '\\(')
      .replaceAll(')', '\\)');
}
