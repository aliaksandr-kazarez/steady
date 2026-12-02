import 'package:meta/meta.dart';

import '../metrics/glucose_stats.dart';
import '../model/time_range.dart';

/// A pattern found in the person's own data. Insights carry numbers,
/// never text: the copy layer turns them into sentences. An insight only
/// exists when its minimum-sample rule is met, so every one can be shown.
@immutable
sealed class Insight {
  const Insight({required this.period, required this.priority});

  /// The time the insight is drawn from.
  final TimeRange period;

  /// Higher shows first.
  final int priority;
}

/// The last seven days against the seven before.
final class WeekOverWeekInsight extends Insight {
  const WeekOverWeekInsight({
    required super.period,
    required super.priority,
    required this.thisWeek,
    required this.lastWeek,
    required this.thisWeekDays,
    required this.lastWeekDays,
  });

  final GlucoseStats thisWeek;
  final GlucoseStats lastWeek;

  /// Days with enough sensor data in each week.
  final int thisWeekDays;
  final int lastWeekDays;

  /// Change in the share of time in range, as a fraction of 1.
  double get timeInRangeChange =>
      thisWeek.timeInRanges.inRange - lastWeek.timeInRanges.inRange;

  double get meanChangeMgdl => thisWeek.meanMgdl! - lastWeek.meanMgdl!;

  @override
  String toString() =>
      'WeekOverWeekInsight(${lastWeek.timeInRanges.inRange} -> '
      '${thisWeek.timeInRanges.inRange})';
}

/// The part of the day with the lowest time in range over the period.
final class DayPartInsight extends Insight {
  const DayPartInsight({
    required super.period,
    required super.priority,
    required this.startHour,
    required this.endHour,
    required this.timeInRange,
    required this.aboveRange,
    required this.belowRange,
    required this.overallTimeInRange,
    required this.days,
  });

  /// Local hours the part runs between, for example 18 and 24.
  final int startHour;
  final int endHour;

  /// Shares of the part's sensor time, as fractions of 1.
  final double timeInRange;
  final double aboveRange;
  final double belowRange;

  /// Time in range over all parts of the same days.
  final double overallTimeInRange;

  /// Days this part had enough sensor data.
  final int days;

  @override
  String toString() =>
      'DayPartInsight($startHour-$endHour, $timeInRange vs '
      '$overallTimeInRange, $days days)';
}

/// The same meal (by title) logged several times.
final class SameMealInsight extends Insight {
  const SameMealInsight({
    required super.period,
    required super.priority,
    required this.title,
    required this.count,
    required this.meanRiseMgdl,
    required this.minRiseMgdl,
    required this.maxRiseMgdl,
    required this.meanPeakMgdl,
  });

  /// The title as the person last wrote it.
  final String title;
  final int count;
  final double meanRiseMgdl;
  final double minRiseMgdl;
  final double maxRiseMgdl;
  final double meanPeakMgdl;

  @override
  String toString() => 'SameMealInsight($title x$count, rise $meanRiseMgdl)';
}

/// Rises after meals that were followed by activity, next to rises after
/// meals that were not. A description of two groups, not a cause.
final class ActivityAfterMealInsight extends Insight {
  const ActivityAfterMealInsight({
    required super.period,
    required super.priority,
    required this.activeCount,
    required this.activeMeanRiseMgdl,
    required this.restCount,
    required this.restMeanRiseMgdl,
  });

  final int activeCount;
  final double activeMeanRiseMgdl;
  final int restCount;
  final double restMeanRiseMgdl;

  @override
  String toString() =>
      'ActivityAfterMealInsight($activeCount: $activeMeanRiseMgdl, '
      '$restCount: $restMeanRiseMgdl)';
}
