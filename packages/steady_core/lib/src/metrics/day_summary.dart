import 'package:meta/meta.dart';

import '../clock.dart';
import '../model/target_range.dart';
import '../model/time_range.dart';
import '../series/glucose_series.dart';
import 'events.dart';
import 'glucose_stats.dart';
import 'json.dart';
import 'night.dart';
import 'today.dart';

/// Everything derived for one local day: stats, lows, rises and the night.
/// Cached in `DerivedCache` under `DerivedKinds.daySummary` by [key].
///
/// For today the day is cut at the clock's now and [isComplete] is false.
@immutable
final class DaySummary {
  const DaySummary({
    required this.day,
    required this.stats,
    required this.lows,
    required this.rises,
    required this.night,
  });

  /// The summary of the local day that contains [date].
  factory DaySummary.of(
    GlucoseSeries series,
    DateTime date, {
    required Clock clock,
    TargetRange range = TargetRange.standard,
  }) {
    final day = localDay(date);
    final now = clock().toUtc();
    final end = now.isBefore(day.end)
        ? (now.isBefore(day.start) ? day.start : now)
        : day.end;
    final period = TimeRange(day.start, end);
    return DaySummary(
      day: day,
      stats: GlucoseStats.of(series, period, range: range),
      lows: detectLows(series, period, range: range),
      rises: detectRises(series, period),
      night: NightSummary.of(series, date, range: range, until: end),
    );
  }

  factory DaySummary.fromJson(Map<String, Object?> json) => DaySummary(
    day: rangeFromJson(json['day']),
    stats: GlucoseStats.fromJson(json['stats']! as Map<String, Object?>),
    lows: [
      for (final e in json['lows']! as List<Object?>)
        LowEvent.fromJson(e! as Map<String, Object?>),
    ],
    rises: [
      for (final e in json['rises']! as List<Object?>)
        RiseEvent.fromJson(e! as Map<String, Object?>),
    ],
    night: NightSummary.fromJson(json['night']! as Map<String, Object?>),
  );

  /// The cache key for the local day that contains [date], `yyyy-MM-dd`.
  static String keyFor(DateTime date) {
    final d = date.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year.toString().padLeft(4, '0')}-${two(d.month)}-${two(d.day)}';
  }

  /// The whole local day, midnight to midnight.
  final TimeRange day;

  /// Stats over the day, up to now for today.
  final GlucoseStats stats;
  final List<LowEvent> lows;
  final List<RiseEvent> rises;
  final NightSummary night;

  String get key => keyFor(day.start);

  /// Local midnight at the start of the day.
  DateTime get date => startOfDay(day.start.toLocal());

  /// False while the day is still going.
  bool get isComplete => stats.period == day;

  Map<String, Object?> toJson() => {
    'day': rangeToJson(day),
    'stats': stats.toJson(),
    'lows': [for (final e in lows) e.toJson()],
    'rises': [for (final e in rises) e.toJson()],
    'night': night.toJson(),
  };

  @override
  bool operator ==(Object other) =>
      other is DaySummary &&
      other.day == day &&
      other.stats == stats &&
      listEquals(other.lows, lows) &&
      listEquals(other.rises, rises) &&
      other.night == night;

  @override
  int get hashCode => Object.hash(
    day,
    stats,
    Object.hashAll(lows),
    Object.hashAll(rises),
    night,
  );

  @override
  String toString() =>
      'DaySummary($key, ${lows.length} lows, ${rises.length} rises, $stats)';
}
