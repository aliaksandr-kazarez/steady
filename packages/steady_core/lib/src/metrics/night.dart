import 'package:meta/meta.dart';

import '../model/glucose_reading.dart';
import '../model/target_range.dart';
import '../model/time_range.dart';
import '../series/glucose_series.dart';
import 'events.dart';
import 'glucose_stats.dart';
import 'json.dart';
import 'thresholds.dart';

/// The local night [MetricThresholds.nightStartHour]:00 to
/// [MetricThresholds.nightEndHour]:00 of the day that contains [date].
TimeRange nightOf(DateTime date) {
  final d = date.toLocal();
  return TimeRange(
    DateTime(d.year, d.month, d.day, MetricThresholds.nightStartHour),
    DateTime(d.year, d.month, d.day, MetricThresholds.nightEndHour),
  );
}

/// What the night looked like: its stats, lows, and the change from the
/// lowest value after [MetricThresholds.dawnFromHour]:00 to the end of the
/// night.
@immutable
final class NightSummary {
  const NightSummary({
    required this.stats,
    required this.lows,
    required this.dawnChangeMgdl,
  });

  /// The night of [date]. With [until] (usually now) the night is cut
  /// there, for a night still in progress.
  factory NightSummary.of(
    GlucoseSeries series,
    DateTime date, {
    TargetRange range = TargetRange.standard,
    DateTime? until,
  }) {
    var night = nightOf(date);
    if (until != null && until.isBefore(night.end)) {
      night = TimeRange(
        night.start,
        until.isBefore(night.start) ? night.start : until,
      );
    }
    return NightSummary(
      stats: GlucoseStats.of(series, night, range: range),
      lows: detectLows(series, night, range: range),
      dawnChangeMgdl: _dawnChange(series, date, night.end),
    );
  }

  factory NightSummary.fromJson(Map<String, Object?> json) => NightSummary(
    stats: GlucoseStats.fromJson(json['stats']! as Map<String, Object?>),
    lows: [
      for (final e in json['lows']! as List<Object?>)
        LowEvent.fromJson(e! as Map<String, Object?>),
    ],
    dawnChangeMgdl: doubleFromJson(json['dawn']),
  );

  static double? _dawnChange(
    GlucoseSeries series,
    DateTime date,
    DateTime until,
  ) {
    final night = nightOf(date);
    final d = night.end.toLocal();
    final from = DateTime(
      d.year,
      d.month,
      d.day,
      MetricThresholds.dawnFromHour,
    );
    final early = series.window(from, until);
    if (early.isEmpty) return null;
    final GlucoseReading last = early.latest!;
    if (night.end.difference(last.time) > MetricThresholds.dawnEndTolerance) {
      return null;
    }
    return last.mgdl - early.minMgdl!;
  }

  final GlucoseStats stats;
  final List<LowEvent> lows;

  /// Value at the end of the night minus the lowest value from
  /// [MetricThresholds.dawnFromHour]:00. Null without a reading near the
  /// end of the night. Never negative.
  final double? dawnChangeMgdl;

  TimeRange get period => stats.period;
  Duration get timeBelowRange => stats.timeBelowRange;

  Map<String, Object?> toJson() => {
    'stats': stats.toJson(),
    'lows': [for (final l in lows) l.toJson()],
    'dawn': dawnChangeMgdl,
  };

  @override
  bool operator ==(Object other) =>
      other is NightSummary &&
      other.stats == stats &&
      listEquals(other.lows, lows) &&
      other.dawnChangeMgdl == dawnChangeMgdl;

  @override
  int get hashCode => Object.hash(stats, Object.hashAll(lows), dawnChangeMgdl);

  @override
  String toString() =>
      'NightSummary(${stats.period}, ${lows.length} lows, '
      'dawn $dawnChangeMgdl)';
}
