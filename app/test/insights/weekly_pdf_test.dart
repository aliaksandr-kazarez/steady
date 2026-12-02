@Tags(['golden'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:steady/features/insights/weekly_pdf.dart';
import 'package:steady_features/steady_features.dart';

/// A fixed report with every kind of content the PDF lays out.
final report = WeeklyReport(
  weekStart: DateTime(2026, 11, 23),
  heading: 'Last week',
  dateLine: '23 to 29 Nov 2026',
  unitNote: 'Glucose in mg/dL.',
  rows: const [
    LabeledValue(
      'Time in range (70 to 180 mg/dL)',
      '74%',
      note: '71% the week before',
    ),
    LabeledValue('Average glucose', '146 mg/dL'),
    LabeledValue('GMI', '6.8%', note: Templates.gmiNote),
  ],
  patterns: const [
    InsightText(
      'Time of day',
      'Over the last 14 days, time in range was lowest between 18:00 and '
          '24:00: 52%, against 74% across the whole day.',
    ),
  ],
  methodology: const InsightCopy().methodology(),
  footer: Templates.footer,
  created: 'Created on 30 Nov 2026.',
);

/// The text drawn on the pages, one line per text line, read back from
/// the uncompressed PDF. The pdf package draws each word as its own
/// `x y Td [(word)]TJ` inside a line transform `1 0 0 1 x y cm`.
List<String> drawnText(List<int> bytes) {
  final pdf = latin1.decode(bytes);
  final op = RegExp(
    r'1 0 0 1 (-?[\d.]+) (-?[\d.]+) cm|'
    r'(-?[\d.]+) (-?[\d.]+) Td \[\(((?:\\.|[^\\)])*)\)\]TJ',
  );
  final lines = <String>[];
  String? cm, key;
  for (final m in op.allMatches(pdf)) {
    if (m[1] != null) {
      cm = '${m[1]} ${m[2]}';
      continue;
    }
    final word = m[5]!
        .replaceAll(r'\(', '(')
        .replaceAll(r'\)', ')')
        .replaceAll(r'\\', r'\');
    final k = '$cm/${m[4]}';
    if (k == key && lines.isNotEmpty) {
      lines[lines.length - 1] += ' $word';
    } else {
      lines.add(word);
      key = k;
    }
  }
  return lines;
}

void main() {
  test('weekly PDF text matches the golden', () async {
    final bytes = await buildWeeklyPdf(report, compress: false);
    expect(latin1.decode(bytes.take(5).toList()), '%PDF-');
    final text = drawnText(bytes).join('\n');
    final golden = File('test/goldens/insights/weekly_pdf.txt');
    if (autoUpdateGoldenFiles) golden.writeAsStringSync('$text\n');
    expect(text, isNotEmpty);
    expect('$text\n', golden.readAsStringSync());
    // Every section is there, and the disclaimer closes it.
    for (final s in [
      'Steady weekly summary',
      'Last week, 23 to 29 Nov 2026',
      'THE WEEK IN NUMBERS',
      'PATTERNS',
      'HOW THE NUMBERS ARE WORKED OUT',
      '1 / 1',
    ]) {
      expect(text, contains(s));
    }
  });

  test('compressed output is a smaller valid PDF', () async {
    final small = await buildWeeklyPdf(report);
    final big = await buildWeeklyPdf(report, compress: false);
    expect(latin1.decode(small.take(5).toList()), '%PDF-');
    expect(small.length, lessThan(big.length));
  });

  test('pdfSafe keeps Latin-1 and maps typographic characters', () {
    expect(pdfSafe('70–180 mg/dL'), '70-180 mg/dL');
    expect(pdfSafe('“Steady” …'), '"Steady" ...');
    expect(pdfSafe('µ ü é'), 'µ ü é');
    expect(pdfSafe('→'), '?');
  });
}
