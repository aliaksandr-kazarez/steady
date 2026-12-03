import 'package:meta/meta.dart';

import '../model/target_range.dart';
import '../model/time_range.dart';
import '../series/glucose_series.dart';
import 'thresholds.dart';
import 'weights.dart';

/// Which side of the range a [GlucoseStretch] is on.
enum StretchKind {
  /// Under the target range's low limit.
  belowRange,

  /// Over the very high limit.
  veryHigh,
}

/// Glucose that stayed under the low limit, or over the very high limit,
/// for at least [MetricThresholds.lowMinDuration] without a break in the
/// data. The span runs from the first reading in the stretch to the end of
/// the time the last one stands for.
@immutable
final class GlucoseStretch {
  GlucoseStretch({
    required this.kind,
    required this.span,
    required this.extremeMgdl,
    required DateTime extremeAt,
  }) : extremeAt = extremeAt.toUtc();

  final StretchKind kind;
  final TimeRange span;

  /// The lowest value of a [StretchKind.belowRange] stretch, or the highest
  /// of a [StretchKind.veryHigh] one.
  final double extremeMgdl;
  final DateTime extremeAt;

  Duration get duration => span.duration;

  @override
  bool operator ==(Object other) =>
      other is GlucoseStretch &&
      other.kind == kind &&
      other.span == span &&
      other.extremeMgdl == extremeMgdl &&
      other.extremeAt == extremeAt;

  @override
  int get hashCode => Object.hash(kind, span, extremeMgdl, extremeAt);

  @override
  String toString() => 'GlucoseStretch($kind, $span, $extremeMgdl)';
}

/// Stretches below the low limit and above the very high limit of [range]
/// inside [period], oldest first. A stretch under way at either end of the
/// period is clipped to it.
List<GlucoseStretch> detectStretches(
  GlucoseSeries series,
  TimeRange period, {
  TargetRange range = TargetRange.standard,
  Duration minimum = MetricThresholds.lowMinDuration,
}) {
  final out = <GlucoseStretch>[];
  final run = <WeightedReading>[];
  StretchKind? kind;
  void flush() {
    final k = kind;
    if (run.isNotEmpty && k != null) {
      final ms = run.last.endMs - run.first.startMs;
      if (ms >= minimum.inMilliseconds) {
        var extreme = run.first;
        for (final w in run) {
          final further = k == StretchKind.belowRange
              ? w.mgdl < extreme.mgdl
              : w.mgdl > extreme.mgdl;
          if (further) extreme = w;
        }
        out.add(
          GlucoseStretch(
            kind: k,
            span: TimeRange(
              DateTime.fromMillisecondsSinceEpoch(
                run.first.startMs,
                isUtc: true,
              ),
              DateTime.fromMillisecondsSinceEpoch(run.last.endMs, isUtc: true),
            ),
            extremeMgdl: extreme.mgdl,
            extremeAt: extreme.reading.time,
          ),
        );
      }
    }
    run.clear();
    kind = null;
  }

  for (final w in weighReadings(series, period)) {
    final k = w.mgdl < range.low
        ? StretchKind.belowRange
        : w.mgdl > range.veryHigh
        ? StretchKind.veryHigh
        : null;
    final contiguous = run.isNotEmpty && run.last.endMs == w.startMs;
    if (!contiguous || k != kind) flush();
    if (k != null) {
      kind = k;
      run.add(w);
    }
  }
  flush();
  return out;
}
