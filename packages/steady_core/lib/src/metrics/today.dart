import '../clock.dart';
import '../model/target_range.dart';
import '../model/time_range.dart';
import '../series/glucose_series.dart';
import 'glucose_stats.dart';

/// The local calendar day that contains [t], from its midnight to the next
/// one. It is 23 or 25 hours long on a daylight saving change.
TimeRange localDay(DateTime t) {
  final local = t.toLocal();
  return TimeRange(
    DateTime(local.year, local.month, local.day),
    DateTime(local.year, local.month, local.day + 1),
  );
}

/// Today so far: from local midnight to now, as given by [clock].
TimeRange todaySoFar(Clock clock) {
  final now = clock();
  return TimeRange(startOfDay(now.toLocal()), now);
}

/// Time in range and average glucose for today so far.
GlucoseStats todayStats(
  GlucoseSeries series, {
  required Clock clock,
  TargetRange range = TargetRange.standard,
}) => GlucoseStats.of(series, todaySoFar(clock), range: range);
