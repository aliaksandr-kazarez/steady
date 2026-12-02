import '../insights/insight_thresholds.dart';
import '../metrics/events.dart';
import '../metrics/thresholds.dart';
import '../model/log_entry.dart';

/// The [rises] that no logged meal accounts for, oldest first, for the
/// "was there a meal?" prompt.
///
/// A meal accounts for a rise when it was logged between
/// [InsightThresholds.unloggedMealLookback] before the rise started and
/// its peak. Rises that start during the night
/// ([MetricThresholds.nightStartHour]:00 to
/// [MetricThresholds.nightEndHour]:00 local) are left out; the night
/// summary describes those.
List<RiseEvent> unloggedRises(
  Iterable<RiseEvent> rises,
  Iterable<MealEntry> meals,
) {
  final mealTimes = [for (final m in meals) m.time];
  return [
    for (final rise in rises)
      if (!_startsAtNight(rise) && !_hasMeal(rise, mealTimes)) rise,
  ];
}

bool _startsAtNight(RiseEvent rise) {
  final hour = rise.span.start.toLocal().hour;
  return hour >= MetricThresholds.nightStartHour &&
      hour < MetricThresholds.nightEndHour;
}

bool _hasMeal(RiseEvent rise, List<DateTime> mealTimes) {
  final from = rise.span.start.subtract(InsightThresholds.unloggedMealLookback);
  return mealTimes.any((t) => !t.isBefore(from) && !t.isAfter(rise.peakAt));
}
