import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../models/ui_models.dart';
import '../theme.dart';
import '../tokens/colors.dart';

/// The "typical day" chart (AGP style): the median glucose of each time of
/// day with the middle 50 % and 90 % of readings around it, over the
/// target band.
///
/// All text arrives formatted: [bandLabels] are the band edges in the
/// person's unit (e.g. "70", "180"), [timeLabels] are spread evenly from
/// midnight to midnight (e.g. "00:00", "12:00", "24:00"). Buckets more than
/// [maxGap] apart break the bands and the line.
class AgpChart extends StatelessWidget {
  const AgpChart({
    super.key,
    required this.percentiles,
    required this.band,
    required this.bandLabels,
    required this.timeLabels,
    required this.semanticLabel,
    this.height = 150,
    this.maxGap = const Duration(minutes: 30),
  });

  final AgpPercentiles percentiles;
  final RangeBand band;
  final (String low, String high) bandLabels;
  final List<String> timeLabels;
  final String semanticLabel;
  final double height;
  final Duration maxGap;

  @override
  Widget build(BuildContext context) {
    final t = context.steady;
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3);
    return Semantics(
      label: semanticLabel,
      child: ExcludeSemantics(
        child: SizedBox(
          height: height,
          width: double.infinity,
          child: CustomPaint(
            painter: _AgpPainter(
              percentiles: percentiles,
              band: band,
              bandLabels: bandLabels,
              timeLabels: timeLabels,
              colors: t.colors,
              micro: t.type.micro,
              scaler: scaler,
              maxGapMinutes: maxGap.inMinutes,
            ),
          ),
        ),
      ),
    );
  }
}

class _AgpPainter extends CustomPainter {
  _AgpPainter({
    required this.percentiles,
    required this.band,
    required this.bandLabels,
    required this.timeLabels,
    required this.colors,
    required this.micro,
    required this.scaler,
    required this.maxGapMinutes,
  });

  final AgpPercentiles percentiles;
  final RangeBand band;
  final (String, String) bandLabels;
  final List<String> timeLabels;
  final SteadyColors colors;
  final TextStyle micro;
  final TextScaler scaler;
  final int maxGapMinutes;

  static const _gutter = 30.0;
  static const _top = 6.0;
  static const _minutesPerDay = 24 * 60;

  TextPainter _text(String s, Color color) => TextPainter(
    text: TextSpan(
      text: s,
      style: micro.copyWith(color: color),
    ),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
  )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    final sample = _text('00', colors.labelTertiary);
    final bottom = size.height - sample.height - 6;
    sample.dispose();
    final plot = Rect.fromLTRB(0, _top, size.width - _gutter, bottom);

    final buckets = percentiles.buckets;
    var hi = 260.0, lo = 40.0;
    for (final b in buckets) {
      hi = math.max(hi, b.p95);
      lo = math.min(lo, b.p5);
    }
    double y(double mgdl) => plot.top + (hi - mgdl) / (hi - lo) * plot.height;
    double x(num minute) => plot.left + minute / _minutesPerDay * plot.width;

    // Target band and its dotted edges.
    final yHigh = y(band.high), yLow = y(band.low);
    canvas.drawRect(
      Rect.fromLTRB(plot.left, yHigh, plot.right, yLow),
      Paint()..color = colors.rangeBandFill,
    );
    final edge = Paint()
      ..strokeWidth = 1
      ..color = colors.rangeBandEdge;
    for (final ey in [yHigh, yLow]) {
      for (var dx = plot.left; dx < plot.right; dx += 6) {
        canvas.drawLine(
          Offset(dx, ey),
          Offset(math.min(dx + 2, plot.right), ey),
          edge,
        );
      }
    }

    // Percentile bands and the median, one run per stretch without gaps.
    final ink = colors.labelPrimary;
    final outer = Paint()..color = ink.withValues(alpha: 0.08);
    final inner = Paint()..color = ink.withValues(alpha: 0.18);
    final median = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = ink;
    for (final run in _runs(buckets)) {
      // Each bucket is drawn at the middle of its bin.
      final half = run.length > 1
          ? (run[1].minuteOfDay - run[0].minuteOfDay) / 2
          : 7.5;
      double mx(AgpBucket b) => x(b.minuteOfDay + half);
      Path area(
        double Function(AgpBucket) top,
        double Function(AgpBucket) low,
      ) {
        final p = Path()..moveTo(mx(run.first), y(top(run.first)));
        for (final b in run.skip(1)) {
          p.lineTo(mx(b), y(top(b)));
        }
        for (final b in run.reversed) {
          p.lineTo(mx(b), y(low(b)));
        }
        return p..close();
      }

      if (run.length == 1) {
        final b = run.single;
        canvas.drawCircle(Offset(mx(b), y(b.p50)), 1.5, Paint()..color = ink);
        continue;
      }
      canvas.drawPath(area((b) => b.p95, (b) => b.p5), outer);
      canvas.drawPath(area((b) => b.p75, (b) => b.p25), inner);
      final line = Path()..moveTo(mx(run.first), y(run.first.p50));
      for (final b in run.skip(1)) {
        line.lineTo(mx(b), y(b.p50));
      }
      canvas.drawPath(line, median);
    }

    // Band labels in the right gutter.
    for (final (label, ly) in [(bandLabels.$2, yHigh), (bandLabels.$1, yLow)]) {
      final tp = _text(label, colors.labelTertiary);
      tp.paint(canvas, Offset(size.width - tp.width, ly - tp.height / 2));
      tp.dispose();
    }

    // Time labels, evenly spread over the day.
    final n = timeLabels.length;
    for (var i = 0; i < n; i++) {
      final tp = _text(timeLabels[i], colors.labelTertiary);
      final cx = n == 1 ? plot.left : plot.left + plot.width * i / (n - 1);
      final left = (cx - tp.width / 2).clamp(0.0, size.width - tp.width);
      tp.paint(canvas, Offset(left, bottom + 6));
      tp.dispose();
    }
  }

  List<List<AgpBucket>> _runs(List<AgpBucket> buckets) {
    final runs = <List<AgpBucket>>[];
    for (final b in buckets) {
      if (runs.isEmpty ||
          b.minuteOfDay - runs.last.last.minuteOfDay > maxGapMinutes) {
        runs.add([b]);
      } else {
        runs.last.add(b);
      }
    }
    return runs;
  }

  @override
  bool shouldRepaint(_AgpPainter old) =>
      old.percentiles != percentiles ||
      old.band != band ||
      old.bandLabels != bandLabels ||
      !_sameLabels(old.timeLabels, timeLabels) ||
      old.colors != colors ||
      old.micro != micro ||
      old.scaler != scaler ||
      old.maxGapMinutes != maxGapMinutes;

  static bool _sameLabels(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
