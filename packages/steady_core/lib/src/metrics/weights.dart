import '../model/glucose_reading.dart';
import '../model/time_range.dart';
import '../series/glucose_series.dart';
import 'thresholds.dart';

/// A reading and the part of a period it stands for, in epoch ms.
final class WeightedReading {
  const WeightedReading(this.reading, this.startMs, this.endMs);

  final GlucoseReading reading;
  final int startMs;
  final int endMs;

  int get ms => endMs - startMs;
  double get mgdl => reading.mgdl;
}

/// The readings that cover part of [period], each with its span: from the
/// reading to the next one, capped at [MetricThresholds.maxSampleWeight]
/// and clipped to the period. The reading just before the period may cover
/// its start. Spans never overlap; readings with no span are left out.
///
/// Two consecutive results are contiguous (no missing data between them)
/// exactly when the first one's `endMs` equals the next one's `startMs`.
List<WeightedReading> weighReadings(GlucoseSeries series, TimeRange period) {
  final from = period.start.millisecondsSinceEpoch;
  final to = period.end.millisecondsSinceEpoch;
  final cap = MetricThresholds.maxSampleWeight.inMilliseconds;
  final readings = series.readings;
  final firstIn = series.lowerBound(period.start);
  final endIn = series.lowerBound(period.end);
  final out = <WeightedReading>[];
  for (var i = firstIn > 0 ? firstIn - 1 : 0; i < endIn; i++) {
    final t = readings[i].time.millisecondsSinceEpoch;
    final next = i + 1 < readings.length
        ? readings[i + 1].time.millisecondsSinceEpoch
        : to;
    var end = t + cap;
    if (next < end) end = next;
    if (to < end) end = to;
    final start = t < from ? from : t;
    if (end > start) out.add(WeightedReading(readings[i], start, end));
  }
  return out;
}

/// The smallest value whose cumulative weight reaches [percent] of the
/// total, over [sorted], which is sorted by value. Equal weights give the nearest
/// rank percentile.
double weightedPercentile(List<WeightedReading> sorted, num percent) {
  var total = 0;
  for (final w in sorted) {
    total += w.ms;
  }
  var cum = 0;
  for (final w in sorted) {
    cum += w.ms;
    if (cum * 100 >= percent * total) return w.mgdl;
  }
  return sorted.last.mgdl;
}
