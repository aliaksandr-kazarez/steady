import 'package:meta/meta.dart';

import '../clock.dart';
import '../meals/meal_response.dart';
import '../metrics/day_summary.dart';
import '../metrics/events.dart';
import '../metrics/glucose_stats.dart';
import '../model/activity_sample.dart';
import '../model/log_entry.dart';
import '../model/target_range.dart';
import '../model/time_range.dart';
import '../series/glucose_series.dart';
import '../score/daily_score.dart';
import 'build_insights.dart';
import 'insight.dart';
import 'insight_thresholds.dart';

/// One day of a [WeeklySummary].
@immutable
final class WeeklyDay {
  const WeeklyDay({required this.summary, required this.score});

  final DaySummary summary;

  /// Null when the day has too little sensor data for a score.
  final DailyScore? score;
}

/// Everything on the one-page weekly summary: seven local days, numbers
/// only.
@immutable
final class WeeklySummary {
  const WeeklySummary({
    required this.week,
    required this.stats,
    required this.previous,
    required this.days,
    required this.lows,
    required this.meals,
    required this.insights,
  });

  /// The summary of the seven local days from the day that contains
  /// [weekStart]. A week still under way is cut at the clock's now.
  factory WeeklySummary.of({
    required GlucoseSeries series,
    required DateTime weekStart,
    required Clock clock,
    Iterable<MealEntry> meals = const [],
    Iterable<ActivityEntry> activities = const [],
    Iterable<ActivitySample> samples = const [],
    TargetRange range = TargetRange.standard,
  }) {
    const n = InsightThresholds.weekDays;
    final first = startOfDay(weekStart.toLocal());
    DateTime day(int i) => DateTime(first.year, first.month, first.day + i);
    final week = TimeRange(first, day(n));
    final now = clock().toUtc();
    final asOf = now.isBefore(week.end)
        ? (now.isBefore(week.start) ? week.start : now)
        : week.end;
    final period = TimeRange(week.start, asOf);
    final weekMeals = [
      for (final m in meals)
        if (period.contains(m.time)) m,
    ];
    final responses = mealResponses(weekMeals, series, now: now, range: range);
    final days = <WeeklyDay>[];
    for (var i = 0; i < n && day(i).isBefore(asOf); i++) {
      final summary = DaySummary.of(series, day(i), clock: clock, range: range);
      days.add(
        WeeklyDay(
          summary: summary,
          score: DailyScore.of(summary.stats, [
            for (final r in responses)
              if (summary.day.contains(r.mealTime)) r,
          ], range: range),
        ),
      );
    }
    return WeeklySummary(
      week: week,
      stats: GlucoseStats.of(series, period, range: range),
      previous: GlucoseStats.of(
        series,
        TimeRange(day(-n), week.start),
        range: range,
      ),
      days: days,
      lows: detectLows(series, period, range: range),
      meals: responses,
      insights: buildInsights(
        series: series,
        now: asOf,
        meals: meals,
        activities: activities,
        samples: samples,
        range: range,
      ),
    );
  }

  /// The whole week, local midnight to local midnight.
  final TimeRange week;

  /// Stats over the week, up to now for a week under way. The period is
  /// seven days, so figures such as GMI are always an early estimate.
  final GlucoseStats stats;

  /// Stats over the seven days before; check `hasData` before comparing.
  final GlucoseStats previous;

  /// The days of the week that have started, oldest first.
  final List<WeeklyDay> days;
  final List<LowEvent> lows;

  /// The response to every meal logged in the week, oldest first.
  final List<MealResponse> meals;
  final List<Insight> insights;

  bool get isComplete => stats.period == week;

  /// How many complete meal responses got [verdict].
  int mealsWith(MealVerdict verdict) =>
      meals.where((m) => m.verdict == verdict).length;

  /// The mean of the daily scores, or null when no day has one.
  int? get averageScore {
    final scores = [for (final d in days) ?d.score?.total];
    if (scores.isEmpty) return null;
    return (scores.reduce((a, b) => a + b) / scores.length).round();
  }
}
