import 'package:meta/meta.dart';

import '../insights/insight_thresholds.dart';
import '../meals/meal_response.dart';
import '../metrics/glucose_stats.dart';
import '../model/target_range.dart';

enum ScorePartKind { timeInRange, steadiness, meals }

/// One part of the day score: its [value] from 0 to 1 and the [weight] it
/// carries in this score. Weights of a score's parts sum to 1.
@immutable
final class ScorePart {
  const ScorePart(this.kind, this.value, this.weight);

  final ScorePartKind kind;
  final double value;
  final double weight;

  /// What this part adds to the total, out of [maxPoints].
  double get points => value * weight * 100;
  double get maxPoints => weight * 100;

  @override
  bool operator ==(Object other) =>
      other is ScorePart &&
      other.kind == kind &&
      other.value == value &&
      other.weight == weight;

  @override
  int get hashCode => Object.hash(kind, value, weight);

  @override
  String toString() => 'ScorePart(${kind.name}, $value x $weight)';
}

/// A 0 to 100 summary of one day, always shown with its parts:
/// time in range, steadiness (from the coefficient of variation) and the
/// share of logged meals that were at or under the high limit of the
/// target range two hours later.
@immutable
final class DailyScore {
  const DailyScore({
    required this.timeInRange,
    required this.steadiness,
    required this.meals,
    required this.mealsCounted,
    required this.mealsUnderTarget,
  });

  /// The score for the period of [stats], or null when it holds under
  /// [InsightThresholds.scoreMinCovered] of sensor data.
  ///
  /// Only complete [meals] with a reading at two hours count. With none,
  /// the score has two parts and their weights grow in proportion.
  static DailyScore? of(
    GlucoseStats stats,
    Iterable<MealResponse> meals, {
    TargetRange range = TargetRange.standard,
  }) {
    final cv = stats.cvPercent;
    if (cv == null || stats.covered < InsightThresholds.scoreMinCovered) {
      return null;
    }
    var counted = 0, under = 0;
    for (final m in meals) {
      final at2h = m.valueAt2hMgdl;
      if (!m.isComplete || at2h == null) continue;
      counted++;
      if (at2h <= range.high) under++;
    }
    final hasMeals = counted > 0;
    final scale = hasMeals ? 1.0 : 1 / (1 - InsightThresholds.scoreMealsWeight);
    return DailyScore(
      timeInRange: ScorePart(
        ScorePartKind.timeInRange,
        stats.timeInRanges.inRange,
        InsightThresholds.scoreTimeInRangeWeight * scale,
      ),
      steadiness: ScorePart(
        ScorePartKind.steadiness,
        (1 - cv / InsightThresholds.scoreCvCeiling).clamp(0.0, 1.0),
        InsightThresholds.scoreSteadinessWeight * scale,
      ),
      meals: hasMeals
          ? ScorePart(
              ScorePartKind.meals,
              under / counted,
              InsightThresholds.scoreMealsWeight,
            )
          : null,
      mealsCounted: counted,
      mealsUnderTarget: under,
    );
  }

  final ScorePart timeInRange;
  final ScorePart steadiness;

  /// Null when no logged meal could be counted.
  final ScorePart? meals;
  final int mealsCounted;
  final int mealsUnderTarget;

  List<ScorePart> get parts => [timeInRange, steadiness, ?meals];

  /// 0 to 100.
  int get total => parts.fold(0.0, (sum, p) => sum + p.points).round();

  @override
  bool operator ==(Object other) =>
      other is DailyScore &&
      other.timeInRange == timeInRange &&
      other.steadiness == steadiness &&
      other.meals == meals &&
      other.mealsCounted == mealsCounted &&
      other.mealsUnderTarget == mealsUnderTarget;

  @override
  int get hashCode => Object.hash(
    timeInRange,
    steadiness,
    meals,
    mealsCounted,
    mealsUnderTarget,
  );

  @override
  String toString() => 'DailyScore($total, $parts)';
}
