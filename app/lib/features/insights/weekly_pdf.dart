import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:steady_features/steady_features.dart';

/// Lays out a [WeeklyReport] as an A4 PDF: the numbers of the week, the
/// patterns, how the numbers are worked out and the footer. Plain black on
/// white with the built-in Helvetica, so it prints anywhere and needs no
/// font files. [compress] is off in tests so the text can be read back.
Future<List<int>> buildWeeklyPdf(
  WeeklyReport report, {
  bool compress = true,
}) async {
  final doc = pw.Document(
    compress: compress,
    title: report.title,
    creator: 'Steady',
    producer: 'Steady',
  );
  final regular = pw.Font.helvetica();
  final bold = pw.Font.helveticaBold();
  const ink = PdfColor.fromInt(0xFF000000);
  const muted = PdfColor.fromInt(0xFF5C5C60);
  const rule = PdfColor.fromInt(0xFFD1D1D6);
  pw.TextStyle style(double size, {bool strong = false, PdfColor? color}) =>
      pw.TextStyle(
        font: strong ? bold : regular,
        fontSize: size,
        color: color ?? ink,
        lineSpacing: 2,
      );
  pw.Widget text(String s, pw.TextStyle st) => pw.Text(pdfSafe(s), style: st);
  pw.Widget section(String title) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 18, bottom: 6),
    child: text(title.toUpperCase(), style(9, strong: true, color: muted)),
  );

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(48, 44, 48, 44),
      footer: (context) => pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          text(report.created, style(8, color: muted)),
          text(
            '${context.pageNumber} / ${context.pagesCount}',
            style(8, color: muted),
          ),
        ],
      ),
      build: (context) => [
        text(report.title, style(18, strong: true)),
        pw.SizedBox(height: 4),
        text('${report.heading}, ${report.dateLine}', style(12)),
        pw.SizedBox(height: 2),
        text(
          [?report.soFar, report.unitNote].join(' '),
          style(10, color: muted),
        ),
        section(report.numbersTitle),
        for (final row in report.rows)
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(vertical: 5),
            decoration: const pw.BoxDecoration(
              border: pw.Border(bottom: pw.BorderSide(color: rule, width: 0.5)),
            ),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  flex: 5,
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      text(row.label, style(10)),
                      if (row.note != null)
                        text(row.note!, style(8, color: muted)),
                    ],
                  ),
                ),
                pw.SizedBox(width: 12),
                pw.Expanded(
                  flex: 2,
                  child: pw.Align(
                    alignment: pw.Alignment.topRight,
                    child: text(row.value, style(10, strong: true)),
                  ),
                ),
              ],
            ),
          ),
        if (report.patterns.isNotEmpty) ...[
          section(report.patternsTitle),
          for (final p in report.patterns)
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 8),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  text(p.title, style(10, strong: true)),
                  text(p.body, style(10)),
                ],
              ),
            ),
        ],
        section(report.methodologyTitle),
        for (final m in report.methodology)
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 6),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                text(m.title, style(8, strong: true, color: muted)),
                text(m.body, style(8, color: muted)),
              ],
            ),
          ),
        pw.SizedBox(height: 10),
        text(report.footer, style(9)),
      ],
    ),
  );
  return doc.save();
}

/// The built-in PDF fonts cover Latin-1 only: map the few typographic
/// characters the copy can contain, and drop anything else outside it.
String pdfSafe(String s) {
  const map = {
    '–': '-', // en dash
    '—': '-', // em dash
    '‘': "'",
    '’': "'",
    '“': '"',
    '”': '"',
    '…': '...',
    ' ': ' ',
    ' ': ' ',
  };
  final out = StringBuffer();
  for (final r in s.runes) {
    final c = String.fromCharCode(r);
    out.write(map[c] ?? (r < 256 ? c : '?'));
  }
  return out.toString();
}
