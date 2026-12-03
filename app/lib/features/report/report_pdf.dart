import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:steady_core/steady_core.dart';
import 'package:steady_features/steady_features.dart';

/// The three weights of Inter the report uses, embedded in the PDF (only
/// the glyphs used), so the report prints any language the same way.
final class ReportFonts {
  const ReportFonts(this.regular, this.medium, this.semiBold);

  final pw.Font regular;
  final pw.Font medium;
  final pw.Font semiBold;

  static const _dir = 'assets/fonts';

  static Future<ReportFonts> load([AssetBundle? bundle]) async {
    final b = bundle ?? rootBundle;
    Future<pw.Font> font(String file) async =>
        pw.Font.ttf(await b.load('$_dir/$file'));
    final (r, m, s) = await (
      font('Inter-Regular.ttf'),
      font('Inter-Medium.ttf'),
      font('Inter-SemiBold.ttf'),
    ).wait;
    return ReportFonts(r, m, s);
  }
}

/// Letter in the United States and Canada, A4 everywhere else.
PdfPageFormat reportPageFormat(String? countryCode) =>
    const {'US', 'CA', 'MX', 'PH'}.contains(countryCode?.toUpperCase())
    ? PdfPageFormat.letter
    : PdfPageFormat.a4;

// Print colors: Steady's light tokens.
const _ink = PdfColor.fromInt(0xFF111114);
const _muted = PdfColor.fromInt(0xFF5C5C63);
const _faint = PdfColor.fromInt(0xFF6C6C70);
const _rule = PdfColor.fromInt(0xFFC7C7CC);
const _hair = PdfColor.fromInt(0xFFE5E5EA);
const _grid = PdfColor.fromInt(0xFFEDEDF0);
const _green = PdfColor.fromInt(0xFF168A62);
const _greenWash = PdfColor.fromInt(0xFFEEF6F2);
const _outer = PdfColor.fromInt(0xFFEDEDEF);
const _inner = PdfColor.fromInt(0xFFD3D3D7);
const _activity = PdfColor.fromInt(0xFF0071A4);

PdfColor bandColor(GlucoseBand b) => switch (b) {
  GlucoseBand.veryLow => const PdfColor.fromInt(0xFFA3000F),
  GlucoseBand.low => const PdfColor.fromInt(0xFFD70015),
  GlucoseBand.inRange => _green,
  GlucoseBand.high => const PdfColor.fromInt(0xFFC96A00),
  GlucoseBand.veryHigh => const PdfColor.fromInt(0xFF8F4A00),
};

/// Lays out a [ClinicReport]: a summary page (time in ranges, statistics,
/// daily pattern, time of day), then the small day charts with highs and
/// lows, then the table of every day and how the numbers are worked out.
/// [onText] sees every string drawn, in order, for tests; [compress] is
/// off in tests.
Future<List<int>> buildReportPdf(
  ClinicReport report, {
  required ReportFonts fonts,
  String? name,
  PdfPageFormat format = PdfPageFormat.a4,
  bool compress = true,
  void Function(String text)? onText,
}) async {
  final doc = pw.Document(
    compress: compress,
    title: report.subject,
    creator: 'Steady',
    producer: 'Steady',
    theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.semiBold),
  );
  final l = _Layout(report, fonts, name, onText);
  const margin = pw.EdgeInsets.fromLTRB(40, 40, 40, 32);
  doc.addPage(
    pw.Page(
      pageFormat: format,
      margin: margin,
      build: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          l.header(),
          pw.SizedBox(height: 14),
          ...l.summary(),
          pw.Spacer(),
          l.footer(context),
        ],
      ),
    ),
  );
  doc.addPage(
    pw.MultiPage(
      pageFormat: format,
      margin: margin,
      header: (context) => l.miniHeader(),
      footer: l.footer,
      build: (context) => [
        ...l.everyDay(),
        ...l.stretches(),
        ...l.table(),
        ...l.methodology(),
      ],
    ),
  );
  return doc.save();
}

final class _Layout {
  _Layout(this.r, this.fonts, this.name, this.onText);

  final ClinicReport r;
  final ReportFonts fonts;
  final String? name;
  final void Function(String)? onText;

  pw.TextStyle st(
    double size, {
    pw.Font? font,
    PdfColor color = _ink,
    double? height,
  }) => pw.TextStyle(
    font: font ?? fonts.regular,
    fontSize: size,
    color: color,
    lineSpacing: height ?? size * 0.32,
  );

  pw.Widget t(
    String s,
    pw.TextStyle style, {
    pw.TextAlign? align,
    int? maxLines,
  }) {
    onText?.call(s);
    return pw.Text(s, style: style, textAlign: align, maxLines: maxLines);
  }

  pw.TextStyle get body => st(8.5);
  pw.TextStyle get small => st(7, color: _faint);
  pw.TextStyle get sub => st(8, color: _muted);

  pw.Widget sectionTitle(String title, String? subtitle, {double top = 18}) =>
      pw.Padding(
        padding: pw.EdgeInsets.only(top: top, bottom: 6),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            t(title, st(11, font: fonts.semiBold)),
            if (subtitle != null) ...[pw.SizedBox(height: 2), t(subtitle, sub)],
          ],
        ),
      );

  pw.Widget header() => pw.Container(
    padding: const pw.EdgeInsets.only(bottom: 10),
    decoration: const pw.BoxDecoration(
      border: pw.Border(bottom: pw.BorderSide(color: _ink, width: 0.75)),
    ),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.end,
      children: [
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              t(r.title, st(19, font: fonts.semiBold, height: 2)),
              pw.SizedBox(height: 3),
              t([?name, r.created].join('  ·  '), sub),
            ],
          ),
        ),
        pw.SizedBox(width: 12),
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            t(r.periodLine, st(10, font: fonts.semiBold)),
            pw.SizedBox(height: 3),
            t(r.detailLine, sub),
          ],
        ),
      ],
    ),
  );

  pw.Widget miniHeader() => pw.Container(
    margin: const pw.EdgeInsets.only(bottom: 4),
    padding: const pw.EdgeInsets.only(bottom: 7),
    decoration: const pw.BoxDecoration(
      border: pw.Border(bottom: pw.BorderSide(color: _rule, width: 0.5)),
    ),
    child: pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        t([r.title, ?name].join('  ·  '), st(8, font: fonts.medium)),
        t('${r.dateLine}  ·  ${r.unit.label}', sub),
      ],
    ),
  );

  pw.Widget footer(pw.Context context) => pw.Container(
    padding: const pw.EdgeInsets.only(top: 8),
    decoration: const pw.BoxDecoration(
      border: pw.Border(top: pw.BorderSide(color: _rule, width: 0.5)),
    ),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Expanded(child: t(Templates.reportFooter, small)),
        pw.SizedBox(width: 16),
        t(ClinicReport.page(context.pageNumber, context.pagesCount), small),
      ],
    ),
  );

  // Page 1.

  List<pw.Widget> summary() => [
    pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.SizedBox(
          width: 228,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              sectionTitle(
                Templates.reportTirTitle,
                Templates.reportTirSub,
                top: 0,
              ),
              tirBar(),
            ],
          ),
        ),
        pw.SizedBox(width: 26),
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              sectionTitle(Templates.reportStatsTitle, r.statsSub, top: 0),
              statsTable(),
              if (r.early != null) ...[
                pw.SizedBox(height: 5),
                t(r.early!, small),
              ],
            ],
          ),
        ),
      ],
    ),
    sectionTitle(Templates.reportPatternTitle, r.patternSub),
    agpChart(),
    pw.SizedBox(height: 10),
    dayPartsTable(),
  ];

  pw.Widget tirBar() {
    const height = 150.0, barWidth = 24.0, gap = 1.5;
    // Bar segments, very high at the top; tiny bands still show.
    final shown = [for (final b in r.bands) b.fraction > 0 ? b.fraction : 0.0];
    final minimum = 3 / height;
    final total = shown.fold(
      0.0,
      (s, f) => s + (f > 0 ? math.max(f, minimum) : 0),
    );
    final segments = <(double, double, PdfColor)>[]; // top, height, color
    var y = 0.0;
    final usable = height - gap * (shown.where((f) => f > 0).length - 1);
    for (final (i, f) in shown.indexed) {
      if (f <= 0) continue;
      final h = usable * math.max(f, minimum) / (total == 0 ? 1 : total);
      segments.add((y, h, bandColor(r.bands[i].band)));
      y += h + gap;
    }
    // Labels spread evenly, so small bands never overlap.
    final rows = <pw.Widget>[
      for (final b in r.bands)
        pw.SizedBox(
          height: height / 5,
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              pw.Expanded(
                child: pw.Column(
                  mainAxisAlignment: pw.MainAxisAlignment.center,
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    t(
                      b.label,
                      st(
                        8.5,
                        font: b.band == GlucoseBand.inRange
                            ? fonts.semiBold
                            : fonts.medium,
                      ),
                    ),
                    t(b.limits, small),
                  ],
                ),
              ),
              pw.SizedBox(
                width: 40,
                child: t(
                  b.percent,
                  st(
                    b.band == GlucoseBand.inRange ? 13 : 10,
                    font: fonts.semiBold,
                    color: b.band == GlucoseBand.inRange ? _green : _ink,
                  ),
                  align: pw.TextAlign.right,
                ),
              ),
              pw.SizedBox(
                width: 72,
                child: t(b.perDay, small, align: pw.TextAlign.right),
              ),
            ],
          ),
        ),
    ];
    return pw.SizedBox(
      height: height,
      child: pw.Row(
        children: [
          pw.CustomPaint(
            size: const PdfPoint(barWidth + 16, height),
            painter: (canvas, size) {
              if (segments.isEmpty) {
                canvas
                  ..setFillColor(_hair)
                  ..drawRect(0, 0, barWidth, height)
                  ..fillPath();
                return;
              }
              for (final (top, h, color) in segments) {
                canvas
                  ..setFillColor(color)
                  ..drawRect(0, height - top - h, barWidth, h)
                  ..fillPath();
              }
              // Leaders from each segment to its evenly spaced label.
              canvas
                ..setStrokeColor(_rule)
                ..setLineWidth(0.5);
              var k = 0;
              for (final (i, f) in shown.indexed) {
                final labelY = height - (i + 0.5) * height / 5;
                double segY;
                if (f > 0) {
                  final (top, h, _) = segments[k++];
                  segY = height - top - h / 2;
                } else {
                  continue;
                }
                canvas
                  ..moveTo(barWidth + 2, segY)
                  ..lineTo(barWidth + 14, labelY)
                  ..strokePath();
              }
            },
          ),
          pw.Expanded(child: pw.Column(children: rows)),
        ],
      ),
    );
  }

  pw.Widget statsTable() {
    final head = st(7.5, font: fonts.medium, color: _muted);
    final before = r.hasBefore;
    final flex = before ? const [5, 2, 2] : const [6, 2];
    return pw.Column(
      children: [
        _row(
          [
            pw.SizedBox(),
            t(Templates.reportThisPeriod, head, align: pw.TextAlign.right),
            if (before)
              t(Templates.reportBefore, head, align: pw.TextAlign.right),
          ],
          flex: flex,
          rule: _rule,
        ),
        for (final s in r.stats)
          _row(
            [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [t(s.label, body), t(s.note, small)],
              ),
              t(
                s.value,
                st(10.5, font: fonts.semiBold),
                align: pw.TextAlign.right,
              ),
              if (before)
                t(s.before, st(9, color: _faint), align: pw.TextAlign.right),
            ],
            flex: flex,
            vertical: 4,
          ),
      ],
    );
  }

  pw.Widget _row(
    List<pw.Widget> cells, {
    required List<int> flex,
    PdfColor rule = _hair,
    double vertical = 3,
    int leftColumns = 1,
  }) => pw.Container(
    padding: pw.EdgeInsets.symmetric(vertical: vertical),
    decoration: pw.BoxDecoration(
      border: pw.Border(bottom: pw.BorderSide(color: rule, width: 0.5)),
    ),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        for (final (i, c) in cells.indexed)
          pw.Expanded(
            flex: flex[i],
            child: pw.Align(
              alignment: i < leftColumns
                  ? pw.Alignment.centerLeft
                  : pw.Alignment.centerRight,
              child: c,
            ),
          ),
      ],
    ),
  );

  /// A table that can run over pages, repeating [header] on each one.
  pw.Widget _table(
    List<pw.Widget> header,
    List<List<pw.Widget>> rows, {
    required List<int> flex,
    int leftColumns = 1,
    double vertical = 3,
    List<pw.Widget>? last,
  }) {
    pw.TableRow row(
      List<pw.Widget> cells, {
      PdfColor rule = _hair,
      bool repeat = false,
    }) => pw.TableRow(
      repeat: repeat,
      verticalAlignment: pw.TableCellVerticalAlignment.middle,
      decoration: pw.BoxDecoration(
        border: pw.Border(bottom: pw.BorderSide(color: rule, width: 0.5)),
      ),
      children: [
        for (final (i, c) in cells.indexed)
          pw.Padding(
            padding: pw.EdgeInsets.symmetric(vertical: vertical),
            child: pw.Align(
              alignment: i < leftColumns
                  ? pw.Alignment.centerLeft
                  : pw.Alignment.centerRight,
              child: c,
            ),
          ),
      ],
    );
    return pw.Table(
      columnWidths: {
        for (final (i, f) in flex.indexed) i: pw.FlexColumnWidth(f.toDouble()),
      },
      children: [
        row(header, rule: _rule, repeat: true),
        for (final r in rows) row(r),
        if (last != null) row(last, rule: _rule),
      ],
    );
  }

  double get _top {
    var top = 300.0;
    for (final b in r.agp.bins) {
      if (b != null && b.p95 > top) top = b.p95;
    }
    return top > 300 ? (top / 50).ceil() * 50.0 : 300;
  }

  pw.Widget agpChart() {
    const height = 176.0, right = 30.0, bottom = 14.0;
    const y0 = 40.0;
    final y1 = _top;
    final f = Formats(unit: r.unit, use24h: r.use24h);
    final range = r.range;
    final legend = pw.Row(
      children: [
        _swatch(_outer),
        t(Templates.reportLegendOuter, small),
        pw.SizedBox(width: 10),
        _swatch(_inner),
        t(Templates.reportLegendInner, small),
        pw.SizedBox(width: 10),
        pw.Container(width: 12, height: 1.4, color: _ink),
        pw.SizedBox(width: 4),
        t(Templates.reportLegendMedian, small),
      ],
    );
    final bins = r.agp.bins;
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        legend,
        pw.SizedBox(height: 6),
        pw.LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints!.maxWidth;
            final plotW = width - right;
            const plotH = height - bottom;
            double yOf(double g) =>
                bottom + plotH * (g.clamp(y0, y1) - y0) / (y1 - y0);
            double xOfMinute(double m) => plotW * m / 1440;
            final binMin = r.agp.binWidth.inMinutes.toDouble();
            final labels = <pw.Widget>[
              for (var h = 0; h <= 24; h += 3)
                pw.Positioned(
                  left:
                      (xOfMinute(h * 60.0) -
                              (h == 0
                                  ? 0
                                  : h == 24
                                  ? 30
                                  : 15))
                          .clamp(0, width - 30),
                  bottom: 0,
                  child: pw.SizedBox(
                    width: 30,
                    child: t(
                      f.hourMinute(h % 24),
                      small,
                      align: h == 0
                          ? pw.TextAlign.left
                          : h == 24
                          ? pw.TextAlign.right
                          : pw.TextAlign.center,
                    ),
                  ),
                ),
              for (final (g, strong) in [
                // The very low label only where it clears the low one.
                if (yOf(range.low) - yOf(range.veryLow) >= 9)
                  (range.veryLow, false),
                (range.low, true),
                (range.high, true),
                (range.veryHigh, false),
                if (y1 - range.veryHigh >= 30) (y1, false),
              ])
                pw.Positioned(
                  left: plotW + 4,
                  bottom: math.min(yOf(g) - 3.5, height - 8),
                  child: t(
                    f.value(g),
                    st(
                      7,
                      font: strong ? fonts.semiBold : fonts.regular,
                      color: strong ? _green : _faint,
                    ),
                  ),
                ),
            ];
            return pw.SizedBox(
              height: height,
              child: pw.Stack(
                children: [
                  pw.CustomPaint(
                    size: PdfPoint(width, height),
                    painter: (canvas, size) {
                      // Target band and limits.
                      canvas
                        ..setFillColor(_greenWash)
                        ..drawRect(
                          0,
                          yOf(range.low),
                          plotW,
                          yOf(range.high) - yOf(range.low),
                        )
                        ..fillPath();
                      canvas
                        ..setStrokeColor(_grid)
                        ..setLineWidth(0.5);
                      for (var h = 0; h <= 24; h += 3) {
                        canvas
                          ..moveTo(xOfMinute(h * 60.0), bottom)
                          ..lineTo(xOfMinute(h * 60.0), height)
                          ..strokePath();
                      }
                      canvas.setStrokeColor(_rule);
                      for (final g in [range.veryLow, range.veryHigh]) {
                        canvas
                          ..moveTo(0, yOf(g))
                          ..lineTo(plotW, yOf(g))
                          ..strokePath();
                      }
                      // Percentile bands, run by run (gaps stay open).
                      for (final run in _runs(bins)) {
                        double x(int i) => xOfMinute((i + 0.5) * binMin);
                        void area(
                          double Function(AgpBin) lo,
                          double Function(AgpBin) hi,
                          PdfColor c,
                        ) {
                          canvas.moveTo(
                            x(run.first),
                            yOf(hi(bins[run.first]!)),
                          );
                          for (final i in run.skip(1)) {
                            canvas.lineTo(x(i), yOf(hi(bins[i]!)));
                          }
                          for (final i in run.reversed) {
                            canvas.lineTo(x(i), yOf(lo(bins[i]!)));
                          }
                          canvas
                            ..closePath()
                            ..setFillColor(c)
                            ..fillPath();
                        }

                        area((b) => b.p5, (b) => b.p95, _outer);
                        area((b) => b.p25, (b) => b.p75, _inner);
                      }
                      // Limits over the bands, dashed.
                      canvas
                        ..setStrokeColor(_green)
                        ..setLineWidth(0.7)
                        ..setLineDashPattern([2, 2]);
                      for (final g in [range.low, range.high]) {
                        canvas
                          ..moveTo(0, yOf(g))
                          ..lineTo(plotW, yOf(g))
                          ..strokePath();
                      }
                      canvas.setLineDashPattern();
                      // Median: ink in range, band colours outside it.
                      _clippedLine(
                        canvas,
                        [
                          for (final run in _runs(bins))
                            [
                              for (final i in run)
                                PdfPoint(
                                  xOfMinute((i + 0.5) * binMin),
                                  yOf(bins[i]!.p50),
                                ),
                            ],
                        ],
                        width: plotW,
                        top: height,
                        low: yOf(range.low),
                        high: yOf(range.high),
                        lineWidth: 1.4,
                      );
                    },
                  ),
                  ...labels,
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  pw.Widget _swatch(PdfColor c) => pw.Padding(
    padding: const pw.EdgeInsets.only(right: 4),
    child: pw.Container(width: 12, height: 6, color: c),
  );

  pw.Widget dayPartsTable() {
    final head = st(7.5, font: fonts.medium, color: _muted);
    const flex = [4, 3, 3, 3, 3];
    return pw.Column(
      children: [
        _row(
          [
            t(Templates.reportPartsTitle, head),
            for (final p in r.dayParts)
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [t(p.name, head), t(p.hours, small)],
              ),
          ],
          flex: flex,
          rule: _rule,
        ),
        for (final (label, values) in [
          (Templates.reportMedian, r.dayParts.map((p) => p.median)),
          (Templates.reportInRange, r.dayParts.map((p) => p.inRange)),
          (Templates.reportBelowRange, r.dayParts.map((p) => p.below)),
          (Templates.reportAboveRange, r.dayParts.map((p) => p.above)),
        ])
          _row(
            [
              t(label, body),
              for (final v in values) t(v, body, align: pw.TextAlign.right),
            ],
            flex: flex,
            vertical: 3.5,
          ),
      ],
    );
  }

  // Page 2: every day, highs and lows.

  List<pw.Widget> everyDay() {
    final rows = <List<ReportDay>>[];
    for (var i = 0; i < r.views.length; i += 7) {
      rows.add(r.views.sublist(i, math.min(i + 7, r.views.length)));
    }
    return [
      sectionTitle(r.daysTitle, Templates.reportDaysSub, top: 12),
      for (final row in rows)
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 12),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < 7; i++) ...[
                if (i > 0) pw.SizedBox(width: 8),
                pw.Expanded(
                  child: i < row.length ? dayTile(row[i]) : pw.SizedBox(),
                ),
              ],
            ],
          ),
        ),
    ];
  }

  /// One scale for every small chart: 40 up to 300, or the highest
  /// reading shown rounded up to 50.
  late final double _tileTop = () {
    var top = 300.0;
    for (final d in r.views) {
      for (final run in d.trace ?? const <List<TracePoint>>[]) {
        for (final p in run) {
          if (p.mgdl > top) top = p.mgdl;
        }
      }
    }
    return (top / 50).ceil() * 50.0;
  }();

  pw.Widget dayTile(ReportDay d) {
    const height = 56.0, marks = 7.0;
    const y0 = 40.0;
    final y1 = _tileTop;
    final range = r.range;
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        t(d.label, st(8, font: fonts.semiBold)),
        pw.SizedBox(height: 3),
        pw.LayoutBuilder(
          builder: (context, constraints) {
            final w = constraints!.maxWidth;
            double yOf(double g) =>
                marks + height * (g.clamp(y0, y1) - y0) / (y1 - y0);
            double xOf(double m) => w * m / 1440;
            return pw.CustomPaint(
              size: PdfPoint(w, height + marks),
              painter: (canvas, size) {
                canvas
                  ..setFillColor(_greenWash)
                  ..drawRect(
                    0,
                    yOf(range.low),
                    w,
                    yOf(range.high) - yOf(range.low),
                  )
                  ..fillPath()
                  ..setStrokeColor(_grid)
                  ..setLineWidth(0.4)
                  ..moveTo(w / 2, marks)
                  ..lineTo(w / 2, marks + height)
                  ..strokePath()
                  ..setStrokeColor(_green)
                  ..setLineDashPattern([1.5, 1.5]);
                for (final g in [range.low, range.high]) {
                  canvas
                    ..moveTo(0, yOf(g))
                    ..lineTo(w, yOf(g))
                    ..strokePath();
                }
                canvas.setLineDashPattern();
                _clippedLine(
                  canvas,
                  [
                    for (final run in d.trace ?? const <List<TracePoint>>[])
                      [
                        for (final p in run)
                          PdfPoint(xOf(p.minute), yOf(p.mgdl)),
                      ],
                  ],
                  width: w,
                  top: marks + height,
                  low: yOf(range.low),
                  high: yOf(range.high),
                  lineWidth: 0.7,
                );
                canvas.setFillColor(_ink);
                for (final m in d.mealMinutes) {
                  final x = xOf(m);
                  canvas
                    ..moveTo(x - 2.2, 0.5)
                    ..lineTo(x + 2.2, 0.5)
                    ..lineTo(x, 4.2)
                    ..closePath()
                    ..fillPath();
                }
                canvas.setFillColor(_activity);
                for (final a in d.activity) {
                  canvas
                    ..drawRect(
                      xOf(a.from),
                      4.6,
                      math.max(xOf(a.to) - xOf(a.from), 1),
                      1.6,
                    )
                    ..fillPath();
                }
              },
            );
          },
        ),
        pw.SizedBox(height: 3),
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            t(d.inRange, st(8, font: fonts.semiBold, color: _green)),
            t(
              d.hasData
                  ? fill(Templates.reportDayAverage, {'value': d.average})
                  : '',
              small,
            ),
          ],
        ),
      ],
    );
  }

  List<pw.Widget> stretches() {
    final head = st(7.5, font: fonts.medium, color: _muted);
    const flex = [4, 4, 3, 3, 3];
    return [
      sectionTitle(Templates.reportStretchTitle, r.stretchSub, top: 8),
      if (r.stretches.isEmpty)
        t(Templates.reportStretchNone, body)
      else ...[
        _table(
          [
            t(Templates.reportDate, head),
            t(Templates.reportBand, head),
            t(Templates.reportStart, head),
            t(Templates.reportLength, head),
            t(Templates.reportExtreme, head),
          ],
          [
            for (final s in r.stretches)
              [
                t(s.date, body),
                t(
                  s.band,
                  st(
                    8.5,
                    font: fonts.medium,
                    color: s.kind == StretchKind.belowRange
                        ? bandColor(GlucoseBand.low)
                        : bandColor(GlucoseBand.veryHigh),
                  ),
                ),
                t(s.start, body),
                t(s.length, body),
                t(s.extreme, body),
              ],
          ],
          flex: flex,
          leftColumns: 2,
        ),
        if (r.stretchMore != null)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 4),
            child: t(r.stretchMore!, small),
          ),
      ],
    ];
  }

  // Page 3: every day as a table, and the method.

  List<pw.Widget> table() {
    final head = st(7, font: fonts.medium, color: _muted);
    const flex = [5, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3];
    String lim(GlucoseBand b) => r.bands.firstWhere((x) => x.band == b).limits;
    List<pw.Widget> cells(ReportDay d, {bool strong = false}) => [
      t(d.tableDate, strong ? st(7.5, font: fonts.semiBold) : st(7.5)),
      t(d.sensor, st(7.5), align: pw.TextAlign.right),
      t(d.average, st(7.5, font: fonts.semiBold), align: pw.TextAlign.right),
      t(d.lowest, st(7.5), align: pw.TextAlign.right),
      t(d.highest, st(7.5), align: pw.TextAlign.right),
      for (final (i, v) in d.bands.indexed)
        t(
          v,
          st(
            7.5,
            font: strong || i == GlucoseBand.inRange.index
                ? fonts.semiBold
                : fonts.regular,
            color: i == GlucoseBand.inRange.index
                ? _green
                : v == '–'
                ? _rule
                : _ink,
          ),
          align: pw.TextAlign.right,
        ),
      t('${d.meals}', st(7.5), align: pw.TextAlign.right),
    ];
    return [
      sectionTitle(Templates.reportTableTitle, r.tableSub, top: 12),
      _table(
        [
          t(Templates.reportDate, head),
          t(Templates.reportSensorCol, head),
          t(Templates.reportAverageCol, head),
          t(Templates.reportLowest, head),
          t(Templates.reportHighest, head),
          for (final b in GlucoseBand.values)
            t(
              lim(b),
              st(
                7,
                font: fonts.medium,
                color: b == GlucoseBand.inRange ? _green : _muted,
              ),
              align: pw.TextAlign.right,
            ),
          t(Templates.reportMeals, head),
        ],
        [for (final d in r.days) cells(d)],
        flex: flex,
        vertical: 3.2,
        last: cells(r.total, strong: true),
      ),
    ];
  }

  List<pw.Widget> methodology() {
    final items = [
      for (final m in r.methodology)
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 6),
          child: pw.RichText(
            text: pw.TextSpan(
              style: st(7.5, color: const PdfColor.fromInt(0xFF3C3C43)),
              children: [
                pw.TextSpan(
                  text: '${m.title}. ',
                  style: st(7.5, font: fonts.semiBold),
                ),
                pw.TextSpan(text: m.body),
              ],
            ),
          ),
        ),
    ];
    for (final m in r.methodology) {
      onText?.call('${m.title}. ${m.body}');
    }
    final half = (items.length + 1) ~/ 2;
    return [
      sectionTitle(Templates.reportMethodTitle, null, top: 22),
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Expanded(child: pw.Column(children: items.sublist(0, half))),
          pw.SizedBox(width: 22),
          pw.Expanded(child: pw.Column(children: items.sublist(half))),
        ],
      ),
    ];
  }
}

/// Indices of [bins] in runs without empty bins.
List<List<int>> _runs(List<AgpBin?> bins) {
  final out = <List<int>>[];
  List<int>? run;
  for (final (i, b) in bins.indexed) {
    if (b == null) {
      run = null;
    } else {
      (run ??= (out..add([])).last).add(i);
    }
  }
  return out;
}

/// Draws [runs] in ink inside the band from [low] to [high], in the high
/// colour above it and the low colour below it, by clipping the same path.
void _clippedLine(
  PdfGraphics canvas,
  List<List<PdfPoint>> runs, {
  required double width,
  required double top,
  required double low,
  required double high,
  required double lineWidth,
}) {
  void path() {
    for (final run in runs) {
      if (run.isEmpty) continue;
      canvas.moveTo(run.first.x, run.first.y);
      for (final p in run.skip(1)) {
        canvas.lineTo(p.x, p.y);
      }
      if (run.length == 1) canvas.lineTo(run.first.x + 0.5, run.first.y);
    }
  }

  for (final (from, to, color) in [
    (low, high, _ink),
    (high, top + 20, bandColor(GlucoseBand.high)),
    (-20.0, low, bandColor(GlucoseBand.low)),
  ]) {
    canvas
      ..saveContext()
      ..drawRect(-2, from, width + 4, to - from)
      ..clipPath()
      ..setStrokeColor(color)
      ..setLineWidth(lineWidth)
      ..setLineJoin(PdfLineJoin.round)
      ..setLineCap(PdfLineCap.round);
    path();
    canvas
      ..strokePath()
      ..restoreContext();
  }
}
