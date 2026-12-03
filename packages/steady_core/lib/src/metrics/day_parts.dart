import 'package:meta/meta.dart';

import '../model/target_range.dart';
import '../model/time_range.dart';
import '../series/glucose_series.dart';
import 'glucose_stats.dart';
import 'weights.dart';

/// One part of the day, summed over every day of a period.
@immutable
final class DayPartStats {
  const DayPartStats({
    required this.startHour,
    required this.endHour,
    required this.covered,
    required this.medianMgdl,
    required this.timeInRanges,
  });

  /// Local hours, from 0 to 24; [endHour] is not included.
  final int startHour;
  final int endHour;

  /// Sensor time in this part over the whole period.
  final Duration covered;

  /// Time-weighted median, or null without data.
  final double? medianMgdl;
  final TimeInRanges timeInRanges;

  bool get hasData => covered > Duration.zero;

  @override
  bool operator ==(Object other) =>
      other is DayPartStats &&
      other.startHour == startHour &&
      other.endHour == endHour &&
      other.covered == covered &&
      other.medianMgdl == medianMgdl &&
      other.timeInRanges == timeInRanges;

  @override
  int get hashCode =>
      Object.hash(startHour, endHour, covered, medianMgdl, timeInRanges);
}

/// Summaries of [period] split by local time of day into parts of
/// [hours] hours from midnight (night, morning, afternoon and evening for
/// the default 6). A reading counts in the part where it was taken.
List<DayPartStats> dayPartStats(
  GlucoseSeries series,
  TimeRange period, {
  TargetRange range = TargetRange.standard,
  int hours = 6,
}) {
  if (hours <= 0 || 24 % hours != 0) {
    throw ArgumentError.value(hours, 'hours', 'must divide 24');
  }
  final count = 24 ~/ hours;
  final parts = List.generate(count, (_) => <WeightedReading>[]);
  for (final w in weighReadings(series, period)) {
    parts[w.reading.time.toLocal().hour ~/ hours].add(w);
  }
  return [
    for (var i = 0; i < count; i++) _part(parts[i], i * hours, hours, range),
  ];
}

DayPartStats _part(
  List<WeightedReading> values,
  int start,
  int hours,
  TargetRange range,
) {
  var total = 0;
  final bands = List<int>.filled(GlucoseBand.values.length, 0);
  for (final w in values) {
    total += w.ms;
    bands[range.classify(w.mgdl).index] += w.ms;
  }
  double f(GlucoseBand b) => total == 0 ? 0 : bands[b.index] / total;
  values.sort((a, b) => a.mgdl.compareTo(b.mgdl));
  return DayPartStats(
    startHour: start,
    endHour: start + hours,
    covered: Duration(milliseconds: total),
    medianMgdl: values.isEmpty ? null : weightedPercentile(values, 50),
    timeInRanges: total == 0
        ? TimeInRanges.zero
        : TimeInRanges(
            veryLow: f(GlucoseBand.veryLow),
            low: f(GlucoseBand.low),
            inRange: f(GlucoseBand.inRange),
            high: f(GlucoseBand.high),
            veryHigh: f(GlucoseBand.veryHigh),
          ),
  );
}
