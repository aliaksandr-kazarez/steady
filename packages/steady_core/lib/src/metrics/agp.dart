import 'package:meta/meta.dart';

import '../model/time_range.dart';
import '../series/glucose_series.dart';
import 'thresholds.dart';
import 'weights.dart';

/// One time-of-day bin of an [AgpProfile]: percentiles of every value seen
/// at that time of day across the period, in mg/dL.
@immutable
final class AgpBin {
  const AgpBin({
    required this.minuteOfDay,
    required this.covered,
    required this.p5,
    required this.p25,
    required this.p50,
    required this.p75,
    required this.p95,
  });

  /// Local minute of day where the bin starts.
  final int minuteOfDay;

  /// Sensor time that fell into this bin over the whole period.
  final Duration covered;

  final double p5;
  final double p25;
  final double p50;
  final double p75;
  final double p95;

  @override
  bool operator ==(Object other) =>
      other is AgpBin &&
      other.minuteOfDay == minuteOfDay &&
      other.covered == covered &&
      other.p5 == p5 &&
      other.p25 == p25 &&
      other.p50 == p50 &&
      other.p75 == p75 &&
      other.p95 == p95;

  @override
  int get hashCode => Object.hash(minuteOfDay, covered, p5, p25, p50, p75, p95);

  @override
  String toString() => 'AgpBin($minuteOfDay, $p5 / $p25 / $p50 / $p75 / $p95)';
}

/// Ambulatory Glucose Profile: every day of a period folded onto one local
/// 24-hour axis, summarised per bin as the 5th, 25th, 50th, 75th and 95th
/// percentiles.
///
/// Values are time-weighted like the other metrics, so one-minute live
/// readings do not outweigh five-minute history. With smoothing on, each
/// percentile line is averaged circularly with its neighbour bins
/// (weights 1, 2, 1), skipping bins without data, so midnight joins up.
@immutable
final class AgpProfile {
  const AgpProfile({
    required this.period,
    required this.binWidth,
    required this.bins,
  });

  factory AgpProfile.of(
    GlucoseSeries series,
    TimeRange period, {
    Duration binWidth = MetricThresholds.agpBinWidth,
    bool smooth = true,
  }) {
    final binMinutes = binWidth.inMinutes;
    if (binMinutes <= 0 || Duration.minutesPerDay % binMinutes != 0) {
      throw ArgumentError.value(binWidth, 'binWidth', 'must divide a day');
    }
    final count = Duration.minutesPerDay ~/ binMinutes;
    final buckets = List.generate(count, (_) => <WeightedReading>[]);
    for (final w in weighReadings(series, period)) {
      final local = w.reading.time.toLocal();
      buckets[(local.hour * 60 + local.minute) ~/ binMinutes].add(w);
    }

    final raw = List<List<double>?>.filled(count, null);
    final covered = List<int>.filled(count, 0);
    for (var b = 0; b < count; b++) {
      final values = buckets[b];
      if (values.isEmpty) continue;
      values.sort((x, y) => x.mgdl.compareTo(y.mgdl));
      for (final w in values) {
        covered[b] += w.ms;
      }
      raw[b] = [
        for (final p in MetricThresholds.agpPercentiles)
          weightedPercentile(values, p),
      ];
    }

    List<double>? smoothed(int b) {
      final mid = raw[b];
      if (!smooth || mid == null) return mid;
      final out = List<double>.filled(mid.length, 0);
      var weight = 0;
      for (final (offset, k) in const [(-1, 1), (0, 2), (1, 1)]) {
        final n = raw[(b + offset + count) % count];
        if (n == null) continue;
        weight += k;
        for (var i = 0; i < out.length; i++) {
          out[i] += n[i] * k;
        }
      }
      return [for (final v in out) v / weight];
    }

    return AgpProfile(
      period: period,
      binWidth: binWidth,
      bins: List.unmodifiable([
        for (var b = 0; b < count; b++)
          if (smoothed(b) case final p?)
            AgpBin(
              minuteOfDay: b * binMinutes,
              covered: Duration(milliseconds: covered[b]),
              p5: p[0],
              p25: p[1],
              p50: p[2],
              p75: p[3],
              p95: p[4],
            )
          else
            null,
      ]),
    );
  }

  final TimeRange period;
  final Duration binWidth;

  /// One entry per bin from local midnight, null where there is no data.
  final List<AgpBin?> bins;

  bool get isEmpty => bins.every((b) => b == null);
}
