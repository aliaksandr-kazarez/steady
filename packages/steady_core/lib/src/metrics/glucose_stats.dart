import 'dart:math' as math;

import 'package:meta/meta.dart';

import '../model/target_range.dart';
import '../model/time_range.dart';
import '../series/glucose_series.dart';
import 'json.dart';
import 'thresholds.dart';
import 'weights.dart';

/// Share of the covered time spent in each consensus band, as fractions
/// of 1. They sum to 1 when there is data and are all 0 when there is not.
@immutable
final class TimeInRanges {
  const TimeInRanges({
    required this.veryLow,
    required this.low,
    required this.inRange,
    required this.high,
    required this.veryHigh,
  });

  static const zero = TimeInRanges(
    veryLow: 0,
    low: 0,
    inRange: 0,
    high: 0,
    veryHigh: 0,
  );

  final double veryLow;
  final double low;
  final double inRange;
  final double high;
  final double veryHigh;

  /// Everything under the low limit, very low included.
  double get belowRange => veryLow + low;

  /// Everything over the high limit, very high included.
  double get aboveRange => high + veryHigh;

  double of(GlucoseBand band) => switch (band) {
    GlucoseBand.veryLow => veryLow,
    GlucoseBand.low => low,
    GlucoseBand.inRange => inRange,
    GlucoseBand.high => high,
    GlucoseBand.veryHigh => veryHigh,
  };

  @override
  bool operator ==(Object other) =>
      other is TimeInRanges &&
      other.veryLow == veryLow &&
      other.low == low &&
      other.inRange == inRange &&
      other.high == high &&
      other.veryHigh == veryHigh;

  @override
  int get hashCode => Object.hash(veryLow, low, inRange, high, veryHigh);

  @override
  String toString() =>
      'TimeInRanges(veryLow: $veryLow, low: $low, inRange: $inRange, '
      'high: $high, veryHigh: $veryHigh)';
}

/// Time-weighted glucose summary for one period.
///
/// Each reading stands for the time from it to the next reading, capped at
/// [MetricThresholds.maxSampleWeight] and clipped to the period, so a run
/// of one-minute live values does not outweigh five-minute history, and a
/// sensor gap counts as missing data rather than as the last value. A
/// reading just before the period start covers the start of the period.
@immutable
final class GlucoseStats {
  GlucoseStats({
    required this.period,
    required this.readingCount,
    required Map<GlucoseBand, Duration> timeInBands,
    required this.meanMgdl,
    required this.sdMgdl,
    required this.minMgdl,
    required this.maxMgdl,
  }) : timeInBands = Map.unmodifiable({
         for (final b in GlucoseBand.values) b: timeInBands[b] ?? Duration.zero,
       });

  /// Computes the summary of [series] over [period], with bands from
  /// [range].
  factory GlucoseStats.of(
    GlucoseSeries series,
    TimeRange period, {
    TargetRange range = TargetRange.standard,
  }) {
    final weighted = weighReadings(series, period);
    var total = 0;
    var sum = 0.0;
    double? lo, hi;
    final bands = List<int>.filled(GlucoseBand.values.length, 0);
    for (final w in weighted) {
      total += w.ms;
      sum += w.mgdl * w.ms;
      bands[range.classify(w.mgdl).index] += w.ms;
      if (lo == null || w.mgdl < lo) lo = w.mgdl;
      if (hi == null || w.mgdl > hi) hi = w.mgdl;
    }
    double? mean, sd;
    if (total > 0) {
      mean = sum / total;
      var sq = 0.0;
      for (final w in weighted) {
        final d = w.mgdl - mean;
        sq += d * d * w.ms;
      }
      sd = math.sqrt(sq / total);
    }
    return GlucoseStats(
      period: period,
      readingCount:
          series.lowerBound(period.end) - series.lowerBound(period.start),
      timeInBands: {
        for (final b in GlucoseBand.values)
          b: Duration(milliseconds: bands[b.index]),
      },
      meanMgdl: mean,
      sdMgdl: sd,
      minMgdl: lo,
      maxMgdl: hi,
    );
  }

  factory GlucoseStats.fromJson(Map<String, Object?> json) {
    final bands = json['bands']! as Map<String, Object?>;
    return GlucoseStats(
      period: rangeFromJson(json['period']),
      readingCount: json['count']! as int,
      timeInBands: {
        for (final b in GlucoseBand.values)
          b: Duration(milliseconds: (bands[b.name] as int?) ?? 0),
      },
      meanMgdl: doubleFromJson(json['mean']),
      sdMgdl: doubleFromJson(json['sd']),
      minMgdl: doubleFromJson(json['min']),
      maxMgdl: doubleFromJson(json['max']),
    );
  }

  Map<String, Object?> toJson() => {
    'period': rangeToJson(period),
    'count': readingCount,
    'bands': {
      for (final e in timeInBands.entries) e.key.name: e.value.inMilliseconds,
    },
    'mean': meanMgdl,
    'sd': sdMgdl,
    'min': minMgdl,
    'max': maxMgdl,
  };

  final TimeRange period;

  /// Readings whose time falls inside [period].
  final int readingCount;

  /// Time spent in each band. Every band is present.
  final Map<GlucoseBand, Duration> timeInBands;

  /// Time-weighted mean in mg/dL, or null when nothing is covered.
  final double? meanMgdl;

  /// Time-weighted standard deviation in mg/dL, or null with no data.
  final double? sdMgdl;

  /// Lowest and highest value that covers part of the period.
  final double? minMgdl;
  final double? maxMgdl;

  /// How much of [period] the readings stand for.
  Duration get covered =>
      timeInBands.values.fold(Duration.zero, (a, b) => a + b);

  bool get hasData => covered > Duration.zero;

  /// Share of [period] with sensor data, 0 to 1 (sensor wear).
  double get coverage => period.isEmpty
      ? 0
      : covered.inMilliseconds / period.duration.inMilliseconds;

  /// Share of covered time in each band.
  TimeInRanges get timeInRanges {
    final total = covered.inMilliseconds;
    if (total == 0) return TimeInRanges.zero;
    double f(GlucoseBand b) => timeInBands[b]!.inMilliseconds / total;
    return TimeInRanges(
      veryLow: f(GlucoseBand.veryLow),
      low: f(GlucoseBand.low),
      inRange: f(GlucoseBand.inRange),
      high: f(GlucoseBand.high),
      veryHigh: f(GlucoseBand.veryHigh),
    );
  }

  /// Time under the low limit, very low included.
  Duration get timeBelowRange =>
      timeInBands[GlucoseBand.veryLow]! + timeInBands[GlucoseBand.low]!;

  /// Coefficient of variation in percent (SD / mean x 100).
  double? get cvPercent {
    final m = meanMgdl, s = sdMgdl;
    return m == null || s == null || m <= 0 ? null : s / m * 100;
  }

  /// Glucose Management Indicator in percent, from the mean.
  double? get gmiPercent {
    final m = meanMgdl;
    return m == null
        ? null
        : MetricThresholds.gmiIntercept + MetricThresholds.gmiSlope * m;
  }

  /// True unless the period spans [MetricThresholds.sufficientPeriod] with
  /// [MetricThresholds.sufficientCoverage] of it covered. Figures such as
  /// GMI are then labelled as an early estimate.
  bool get isEarlyEstimate =>
      period.duration < MetricThresholds.sufficientPeriod ||
      coverage < MetricThresholds.sufficientCoverage;

  @override
  bool operator ==(Object other) =>
      other is GlucoseStats &&
      other.period == period &&
      other.readingCount == readingCount &&
      GlucoseBand.values.every((b) => other.timeInBands[b] == timeInBands[b]) &&
      other.meanMgdl == meanMgdl &&
      other.sdMgdl == sdMgdl &&
      other.minMgdl == minMgdl &&
      other.maxMgdl == maxMgdl;

  @override
  int get hashCode => Object.hash(
    period,
    readingCount,
    Object.hashAll(GlucoseBand.values.map((b) => timeInBands[b])),
    meanMgdl,
    sdMgdl,
    minMgdl,
    maxMgdl,
  );

  @override
  String toString() =>
      'GlucoseStats($period, $readingCount readings, covered $covered, '
      'mean $meanMgdl, sd $sdMgdl, $timeInRanges)';
}
