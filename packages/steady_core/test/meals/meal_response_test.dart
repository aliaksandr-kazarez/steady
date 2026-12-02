import 'dart:convert';

import 'package:steady_core/steady_core.dart';
import 'package:test/test.dart';

import '../metrics/fixtures.dart';
import 'meal_fixtures.dart';

void main() {
  // Lunch at 12:00; the window ends at 15:00.
  const lunch = 720;
  final done = at(lunch + 180);

  MealResponse respond(
    List<GlucoseReading> readings, {
    DateTime? now,
    TargetRange range = TargetRange.standard,
  }) => MealResponse.of(
    meal('m1', lunch),
    GlucoseSeries.resolve(readings),
    now: now ?? done,
    range: range,
  );

  group('verdict', () {
    test('a rise of 20 is steady', () {
      final r = respond(mealCurve(lunch, peak: 120));
      expect(r.status, MealResponseStatus.complete);
      expect(r.baselineMgdl, 100);
      expect(r.peakMgdl, 120);
      expect(r.peakAt, at(lunch + 45));
      expect(r.riseMgdl, 20);
      expect(r.timeToPeak, const Duration(minutes: 45));
      expect(r.verdict, MealVerdict.steady);
    });

    test('a rise of 45 that stays under the high limit is a small bump', () {
      final r = respond(mealCurve(lunch, peak: 145));
      expect(r.riseMgdl, 45);
      expect(r.verdict, MealVerdict.smallBump);
      // Down 3 per 5 minutes from 145: 109 at 60 minutes after the peak is
      // the first reading within 10 of the starting 100.
      expect(r.backNearBaselineAt, at(lunch + 105));
      expect(r.valueAt2hMgdl, 100);
    });

    test('a rise of 70 is a spike', () {
      final r = respond(mealCurve(lunch, peak: 170));
      expect(r.riseMgdl, 70);
      expect(r.verdict, MealVerdict.spike);
    });

    test('a rise of 40 that peaks above the high limit is a spike', () {
      final readings = mealCurve(lunch, baseline: 150, peak: 190);
      expect(respond(readings).verdict, MealVerdict.spike);
      // With a higher limit the same curve is a small bump.
      expect(
        respond(
          readings,
          range: TargetRange.standard.copyWith(high: 200),
        ).verdict,
        MealVerdict.smallBump,
      );
    });

    test('a rise of 15 is steady even when it peaks above the high limit', () {
      final r = respond(mealCurve(lunch, baseline: 170, peak: 185));
      expect(r.riseMgdl, 15);
      expect(r.verdict, MealVerdict.steady);
    });

    test('thresholds: 30 and 60 are both a small bump', () {
      const range = TargetRange.standard;
      expect(MealResponse.verdictFor(29.9, 130, range), MealVerdict.steady);
      expect(MealResponse.verdictFor(30, 130, range), MealVerdict.smallBump);
      expect(MealResponse.verdictFor(60, 160, range), MealVerdict.smallBump);
      expect(MealResponse.verdictFor(60.1, 160, range), MealVerdict.spike);
      expect(MealResponse.verdictFor(30, 180, range), MealVerdict.smallBump);
      expect(MealResponse.verdictFor(30, 180.5, range), MealVerdict.spike);
    });

    test('glucose that only falls has a rise of zero and is steady', () {
      final r = respond(every(5, lunch - 30, lunch + 185, (m) => 200 - m / 10));
      expect(r.riseMgdl, 0);
      expect(r.verdict, MealVerdict.steady);
      expect(r.backNearBaselineAt, isNotNull);
    });
  });

  group('starting level', () {
    test(
      'is the median of the 30 minutes before, so one outlier is ignored',
      () {
        final r = respond([
          r0(lunch - 35, 300), // outside the lookback
          r0(lunch - 30, 96),
          r0(lunch - 20, 98),
          r0(lunch - 10, 160), // compression artefact
          r0(lunch, 100),
          ...every(5, lunch + 5, lunch + 185, (_) => 104),
        ]);
        // Median of 96, 98, 100, 160.
        expect(r.baselineMgdl, 99);
        expect(r.riseMgdl, 5);
      },
    );

    test('one reading before the meal is not enough', () {
      final r = respond([
        r0(lunch - 5, 100),
        ...every(5, lunch + 5, lunch + 185, (_) => 150),
      ]);
      expect(r.status, MealResponseStatus.insufficientData);
      expect(r.baselineMgdl, isNull);
      expect(r.verdict, isNull);
      expect(r.riseMgdl, isNull);
    });
  });

  group('status', () {
    test('pending until the window is over, with the peak so far', () {
      final readings = mealCurve(lunch, peak: 170);
      final early = respond(readings, now: at(lunch + 30));
      expect(early.status, MealResponseStatus.pending);
      expect(early.verdict, isNull);
      // 30 of 45 minutes up a 70 rise.
      expect(early.peakMgdl, closeTo(146.67, 0.01));
      expect(early.valueAt2hMgdl, isNull);

      final late = respond(readings, now: at(lunch + 179));
      expect(late.isPending, isTrue);
      expect(late.peakMgdl, 170);
      expect(late.valueAt2hMgdl, 100);

      expect(respond(readings, now: at(lunch + 180)).isComplete, isTrue);
    });

    test('pending with no numbers right after logging', () {
      final r = respond(
        every(5, lunch - 30, lunch - 1, (_) => 100),
        now: at(lunch),
      );
      expect(r.status, MealResponseStatus.pending);
      expect(r.baselineMgdl, 100);
      expect(r.peakMgdl, isNull);
    });

    test('a window with sensor data for under 70% of it has no verdict', () {
      // 100 of 180 minutes are missing: 80 / 180 = 44% covered.
      final gappy = [
        ...every(5, lunch - 30, lunch + 40, (_) => 100),
        ...every(5, lunch + 140, lunch + 185, (_) => 100),
      ];
      // The last reading before the gap stands for 15 minutes.
      expect(
        GlucoseStats.of(
          GlucoseSeries.resolve(gappy),
          MealResponse.windowOf(at(lunch)),
        ).coverage,
        closeTo(90 / 180, 1e-9),
      );
      final r = respond(gappy);
      expect(r.status, MealResponseStatus.insufficientData);
      expect(r.verdict, isNull);
      expect(r.peakMgdl, isNull);
    });

    test('a short gap still leaves a verdict (75% covered)', () {
      final r = respond([
        ...every(5, lunch - 30, lunch + 40, (_) => 100),
        ...every(5, lunch + 95, lunch + 185, (_) => 100),
      ]);
      expect(r.status, MealResponseStatus.complete);
      expect(r.verdict, MealVerdict.steady);
    });

    test('no readings after the meal at all', () {
      final r = respond(every(5, lunch - 30, lunch + 1, (_) => 100));
      expect(r.status, MealResponseStatus.insufficientData);
    });
  });

  test('not back near the starting level inside the window', () {
    final r = respond(
      mealCurve(lunch, peak: 180, peakAfter: 60, backAfter: 400),
    );
    expect(r.isComplete, isTrue);
    expect(r.backNearBaselineAt, isNull);
  });

  test('15-minute data (LibreLinkUp graph) still gives a verdict', () {
    final r = respond([
      for (final g in mealCurve(lunch, peak: 150))
        if (g.time.difference(at(lunch)).inMinutes % 15 == 0) g,
    ]);
    expect(r.status, MealResponseStatus.complete);
    expect(r.peakMgdl, 150);
    expect(r.verdict, MealVerdict.smallBump);
    expect(r.valueAt2hMgdl, 100);
  });

  test('mealResponses sorts by time and flags a shared window', () {
    final series = GlucoseSeries.resolve([
      ...mealCurve(lunch, peak: 150),
      ...every(5, lunch + 190, lunch + 600, (_) => 100),
    ]);
    final out = mealResponses(
      [
        meal('late', lunch + 300),
        meal('snack', lunch + 90),
        meal('lunch', lunch),
      ],
      series,
      now: at(lunch + 600),
    );
    expect(out.map((r) => r.mealId), ['lunch', 'snack', 'late']);
    expect(out.map((r) => r.otherMealInWindow), [true, false, false]);
  });

  test('JSON round trip, complete and insufficient', () {
    for (final r in [
      respond(mealCurve(lunch, peak: 145)),
      respond(mealCurve(lunch, peak: 170), now: at(lunch + 30)),
      respond(const []),
    ]) {
      final json = jsonDecode(jsonEncode(r.toJson())) as Map<String, Object?>;
      expect(MealResponse.fromJson(json), r);
      expect(MealResponse.fromJson(json).hashCode, r.hashCode);
    }
  });
}

GlucoseReading r0(num minute, double mgdl) => r(minute, mgdl);
