import '../clock.dart';
import '../meals/meal_response.dart';
import '../metrics/glucose_stats.dart';
import '../metrics/steps.dart';
import '../model/activity_sample.dart';
import '../model/log_entry.dart';
import '../model/target_range.dart';
import '../model/time_range.dart';
import '../series/glucose_series.dart';
import 'insight.dart';
import 'insight_thresholds.dart';

/// Every insight the data supports as of [now], highest priority first.
///
/// Week over week always compares the last two weeks of complete local
/// days. The other patterns look at the [days] complete days before today,
/// plus today so far for meals. A pattern with fewer than
/// [InsightThresholds.minSamples] samples on any side is left out, so an
/// empty list is a normal result.
List<Insight> buildInsights({
  required GlucoseSeries series,
  required DateTime now,
  Iterable<MealEntry> meals = const [],
  Iterable<ActivityEntry> activities = const [],
  Iterable<ActivitySample> samples = const [],
  TargetRange range = TargetRange.standard,
  int days = InsightThresholds.patternDays,
}) {
  final today = startOfDay(now.toLocal());
  final period = TimeRange(_day(today, -days), now);
  final periodMeals = [
    for (final m in meals)
      if (period.contains(m.time)) m,
  ];
  final responses = mealResponses(periodMeals, series, now: now, range: range);
  final pairs = <(MealEntry, MealResponse)>[];
  final byId = {for (final m in periodMeals) m.id: m};
  for (final r in responses) {
    if (r.isComplete) pairs.add((byId[r.mealId]!, r));
  }
  final out = <Insight>[
    ?weekOverWeek(series, now: now, range: range),
    ?hardestDayPart(series, now: now, range: range, days: days),
    ...sameMeals(pairs, period),
    ?activityAfterMeals(
      pairs,
      period,
      activities: activities,
      samples: samples,
    ),
  ];
  // A stable order for equal priorities: the order built above.
  final indexed = [for (var i = 0; i < out.length; i++) (i, out[i])];
  indexed.sort((a, b) {
    final c = b.$2.priority.compareTo(a.$2.priority);
    return c != 0 ? c : a.$1.compareTo(b.$1);
  });
  return [for (final e in indexed) e.$2];
}

/// Local midnight [offset] days from [day], correct across daylight
/// saving changes.
DateTime _day(DateTime day, int offset) =>
    DateTime(day.year, day.month, day.day + offset);

bool _enough(GlucoseStats stats) =>
    stats.coverage >= InsightThresholds.sampleMinCoverage;

/// The [count] complete local days before today that have enough sensor
/// data, counted from [firstOffset] days back.
int _daysWithData(
  GlucoseSeries series,
  DateTime today,
  int firstOffset,
  int count,
  TargetRange range,
) {
  var n = 0;
  for (var i = 0; i < count; i++) {
    final day = TimeRange(
      _day(today, -firstOffset - i),
      _day(today, -firstOffset - i + 1),
    );
    if (_enough(GlucoseStats.of(series, day, range: range))) n++;
  }
  return n;
}

/// The seven complete days before today against the seven before those.
/// Null unless both weeks have at least [InsightThresholds.minSamples]
/// days with sensor data for [InsightThresholds.sampleMinCoverage] of the
/// day.
WeekOverWeekInsight? weekOverWeek(
  GlucoseSeries series, {
  required DateTime now,
  TargetRange range = TargetRange.standard,
}) {
  const week = InsightThresholds.weekDays;
  final today = startOfDay(now.toLocal());
  final thisDays = _daysWithData(series, today, 1, week, range);
  final lastDays = _daysWithData(series, today, 1 + week, week, range);
  if (thisDays < InsightThresholds.minSamples ||
      lastDays < InsightThresholds.minSamples) {
    return null;
  }
  final mid = _day(today, -week);
  final start = _day(today, -2 * week);
  final thisWeek = GlucoseStats.of(series, TimeRange(mid, today), range: range);
  final lastWeek = GlucoseStats.of(series, TimeRange(start, mid), range: range);
  final change = (thisWeek.timeInRanges.inRange - lastWeek.timeInRanges.inRange)
      .abs();
  return WeekOverWeekInsight(
    period: TimeRange(start, today),
    priority: 50 + (change * 100).round().clamp(0, 30),
    thisWeek: thisWeek,
    lastWeek: lastWeek,
    thisWeekDays: thisDays,
    lastWeekDays: lastDays,
  );
}

/// The part of the day (six-hour blocks from midnight) with the lowest
/// time in range over the [days] complete days before today.
///
/// Null unless every part has at least [InsightThresholds.minSamples] days
/// with enough sensor data, and the lowest part is at least
/// [InsightThresholds.dayPartMinGap] under the figure for all parts.
DayPartInsight? hardestDayPart(
  GlucoseSeries series, {
  required DateTime now,
  TargetRange range = TargetRange.standard,
  int days = InsightThresholds.patternDays,
}) {
  const hours = InsightThresholds.dayPartHours;
  const parts = 24 ~/ hours;
  final today = startOfDay(now.toLocal());
  final covered = List<int>.filled(parts, 0);
  final inRange = List<int>.filled(parts, 0);
  final above = List<int>.filled(parts, 0);
  final below = List<int>.filled(parts, 0);
  final counted = List<int>.filled(parts, 0);
  for (var d = 1; d <= days; d++) {
    final day = _day(today, -d);
    for (var p = 0; p < parts; p++) {
      final stats = GlucoseStats.of(
        series,
        TimeRange(
          DateTime(day.year, day.month, day.day, p * hours),
          DateTime(day.year, day.month, day.day, (p + 1) * hours),
        ),
        range: range,
      );
      if (!_enough(stats)) continue;
      counted[p]++;
      covered[p] += stats.covered.inMilliseconds;
      inRange[p] += stats.timeInBands[GlucoseBand.inRange]!.inMilliseconds;
      above[p] +=
          stats.timeInBands[GlucoseBand.high]!.inMilliseconds +
          stats.timeInBands[GlucoseBand.veryHigh]!.inMilliseconds;
      below[p] += stats.timeBelowRange.inMilliseconds;
    }
  }
  if (counted.any((n) => n < InsightThresholds.minSamples)) return null;
  var lowest = 0;
  for (var p = 1; p < parts; p++) {
    if (inRange[p] / covered[p] < inRange[lowest] / covered[lowest]) lowest = p;
  }
  final overall =
      inRange.reduce((a, b) => a + b) / covered.reduce((a, b) => a + b);
  final share = inRange[lowest] / covered[lowest];
  final gap = overall - share;
  if (gap < InsightThresholds.dayPartMinGap) return null;
  return DayPartInsight(
    period: TimeRange(_day(today, -days), today),
    priority: 45 + (gap * 100).round().clamp(0, 30),
    startHour: lowest * hours,
    endHour: (lowest + 1) * hours,
    timeInRange: share,
    aboveRange: above[lowest] / covered[lowest],
    belowRange: below[lowest] / covered[lowest],
    overallTimeInRange: overall,
    days: counted[lowest],
  );
}

/// The key meals are grouped by: the title in lower case with runs of
/// white space collapsed.
String mealKey(String title) =>
    title.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

/// One insight per meal title that has at least
/// [InsightThresholds.minSamples] complete responses among [meals], most
/// logged first, at most [InsightThresholds.sameMealMax].
List<SameMealInsight> sameMeals(
  Iterable<(MealEntry, MealResponse)> meals,
  TimeRange period,
) {
  final groups = <String, List<(MealEntry, MealResponse)>>{};
  for (final pair in meals) {
    final key = mealKey(pair.$1.title);
    if (key.isEmpty || !pair.$2.isComplete) continue;
    groups.putIfAbsent(key, () => []).add(pair);
  }
  final out = <SameMealInsight>[];
  for (final group in groups.values) {
    if (group.length < InsightThresholds.minSamples) continue;
    group.sort((a, b) => a.$1.time.compareTo(b.$1.time));
    final rises = [for (final g in group) g.$2.riseMgdl!];
    final peaks = [for (final g in group) g.$2.peakMgdl!];
    out.add(
      SameMealInsight(
        period: period,
        priority: 40 + group.length.clamp(0, 9),
        title: group.last.$1.title.trim(),
        count: group.length,
        meanRiseMgdl: _mean(rises),
        minRiseMgdl: rises.reduce((a, b) => a < b ? a : b),
        maxRiseMgdl: rises.reduce((a, b) => a > b ? a : b),
        meanPeakMgdl: _mean(peaks),
      ),
    );
  }
  out.sort((a, b) {
    final c = b.count.compareTo(a.count);
    return c != 0 ? c : a.title.compareTo(b.title);
  });
  return out.take(InsightThresholds.sameMealMax).toList();
}

/// Whether [meal] was followed by activity: within
/// [InsightThresholds.activityAfterMeal] of it there was a logged activity
/// or a recorded workout of at least
/// [InsightThresholds.activityMinDuration], or at least
/// [InsightThresholds.activityMinSteps] steps. Sleep never counts.
bool activeAfter(
  MealEntry meal, {
  Iterable<ActivityEntry> activities = const [],
  Iterable<ActivitySample> samples = const [],
}) {
  final from = meal.time;
  final to = meal.time.add(InsightThresholds.activityAfterMeal);
  Duration overlap(DateTime start, DateTime end) {
    final a = start.isAfter(from) ? start : from;
    final b = end.isBefore(to) ? end : to;
    return b.isAfter(a) ? b.difference(a) : Duration.zero;
  }

  for (final a in activities) {
    if (overlap(a.time, a.end) >= InsightThresholds.activityMinDuration) {
      return true;
    }
  }
  for (final s in samples) {
    if (s.kind == ActivitySampleKind.workout &&
        overlap(s.start, s.end) >= InsightThresholds.activityMinDuration) {
      return true;
    }
  }
  return stepsIn(samples, TimeRange(from, to)) >=
      InsightThresholds.activityMinSteps;
}

/// The average rise after meals followed by activity next to the average
/// after the others. Null unless both groups hold at least
/// [InsightThresholds.minSamples] complete meals.
ActivityAfterMealInsight? activityAfterMeals(
  Iterable<(MealEntry, MealResponse)> meals,
  TimeRange period, {
  Iterable<ActivityEntry> activities = const [],
  Iterable<ActivitySample> samples = const [],
}) {
  final active = <double>[], rest = <double>[];
  for (final (meal, response) in meals) {
    if (!response.isComplete) continue;
    (activeAfter(meal, activities: activities, samples: samples)
            ? active
            : rest)
        .add(response.riseMgdl!);
  }
  if (active.length < InsightThresholds.minSamples ||
      rest.length < InsightThresholds.minSamples) {
    return null;
  }
  final a = _mean(active), r = _mean(rest);
  return ActivityAfterMealInsight(
    period: period,
    priority: 48 + (a - r).abs().round().clamp(0, 30),
    activeCount: active.length,
    activeMeanRiseMgdl: a,
    restCount: rest.length,
    restMeanRiseMgdl: r,
  );
}

double _mean(List<double> values) =>
    values.reduce((a, b) => a + b) / values.length;
