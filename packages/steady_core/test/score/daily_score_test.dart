import 'package:steady_core/steady_core.dart';
import 'package:test/test.dart';

import '../meals/meal_fixtures.dart';
import '../metrics/fixtures.dart';

/// Four hours: the first two at [a], the last two at [b].
GlucoseStats halves(double a, double b) => GlucoseStats.of(
  GlucoseSeries.resolve(every(5, 0, 240, (m) => m < 120 ? a : b)),
  span(0, 240),
);

void main() {
  test('no meals: two parts, weights rescaled to sum to 1', () {
    // Mean 120, SD 20, CV 16.67%: steadiness 1 - 16.67 / 50 = 0.6667.
    final score = DailyScore.of(halves(100, 140), const [])!;
    expect(score.meals, isNull);
    expect(score.parts, hasLength(2));
    expect(score.timeInRange.value, 1);
    expect(score.timeInRange.weight, closeTo(0.60 / 0.85, 1e-9));
    expect(score.steadiness.value, closeTo(2 / 3, 1e-9));
    expect(score.steadiness.weight, closeTo(0.25 / 0.85, 1e-9));
    // 70.59 + 29.41 x 0.6667 = 90.2.
    expect(score.total, 90);
  });

  test('half the time above range', () {
    // Mean 150, SD 50, CV 33.33%: steadiness 0.3333. Time in range 0.5.
    final score = DailyScore.of(halves(100, 200), const [])!;
    expect(score.timeInRange.value, 0.5);
    expect(score.steadiness.value, closeTo(1 / 3, 1e-9));
    // 70.59 x 0.5 + 29.41 x 0.3333 = 45.1.
    expect(score.total, 45);
  });

  test('with meals: 60 / 25 / 15', () {
    final score = DailyScore.of(halves(100, 140), [
      response('a', 0, rise: 20, at2h: 120),
      response('b', 10, rise: 50, at2h: 180), // at the limit counts as under
      response('c', 20, rise: 90, at2h: 181),
    ])!;
    expect(score.mealsCounted, 3);
    expect(score.mealsUnderTarget, 2);
    expect(score.meals!.value, closeTo(2 / 3, 1e-9));
    expect(score.parts.map((p) => p.weight), [0.60, 0.25, 0.15]);
    // 60 + 25 x 0.6667 + 15 x 0.6667 = 86.67.
    expect(score.total, 87);
    expect(
      score.parts.map((p) => p.points).reduce((a, b) => a + b),
      closeTo(86.67, 0.01),
    );
  });

  test('the meal limit follows the target range', () {
    final score = DailyScore.of(halves(100, 140), [
      response('a', 0, rise: 20, at2h: 150),
    ], range: TargetRange.standard.copyWith(high: 140))!;
    expect(score.mealsUnderTarget, 0);
  });

  test('pending meals and meals without a 2 h reading are not counted', () {
    final score = DailyScore.of(halves(100, 140), [
      MealResponse(
        mealId: 'p',
        mealTime: at(0),
        status: MealResponseStatus.pending,
        baselineMgdl: 100,
        peakMgdl: 190,
        peakAt: at(30),
        valueAt2hMgdl: 185,
      ),
      MealResponse(
        mealId: 'n',
        mealTime: at(0),
        status: MealResponseStatus.complete,
        baselineMgdl: 100,
        peakMgdl: 120,
        peakAt: at(30),
        verdict: MealVerdict.steady,
      ),
    ])!;
    expect(score.meals, isNull);
    expect(score.total, 90);
  });

  test('steadiness is clamped at 0 for a CV over 50%', () {
    // Mean 220, SD 180, CV 81.8%.
    final score = DailyScore.of(halves(40, 400), const [])!;
    expect(score.steadiness.value, 0);
    expect(score.timeInRange.value, 0);
    expect(score.total, 0);
  });

  test('a flat day in range scores 100', () {
    expect(DailyScore.of(halves(110, 110), const [])!.total, 100);
  });

  test('under 2 hours of sensor data gives no score', () {
    final short = GlucoseStats.of(
      GlucoseSeries.resolve(every(5, 0, 115, (_) => 100)),
      span(0, 240),
    );
    expect(short.covered, const Duration(minutes: 125));
    expect(DailyScore.of(short, const []), isNotNull);
    final shorter = GlucoseStats.of(
      GlucoseSeries.resolve(every(5, 0, 100, (_) => 100)),
      span(0, 240),
    );
    expect(shorter.covered, const Duration(minutes: 110));
    expect(DailyScore.of(shorter, const []), isNull);
    expect(
      DailyScore.of(
        GlucoseStats.of(GlucoseSeries.empty, span(0, 240)),
        const [],
      ),
      isNull,
    );
  });

  test('weights in the thresholds sum to 1', () {
    expect(
      InsightThresholds.scoreTimeInRangeWeight +
          InsightThresholds.scoreSteadinessWeight +
          InsightThresholds.scoreMealsWeight,
      closeTo(1, 1e-12),
    );
  });
}
