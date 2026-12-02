import 'dart:convert';

import 'package:steady_core/steady_core.dart';
import 'package:test/test.dart';

import 'fixtures.dart';

void main() {
  group('detectLows', () {
    test('15 minutes under 70 is a low', () {
      // 65 at 10, 60 at 15, 55 at 20; back to 80 at 25: 15 min under 70.
      final s = GlucoseSeries.resolve([
        ...every(5, 0, 10, (_) => 90),
        r(10, 65),
        r(15, 60),
        r(20, 55),
        ...every(5, 25, 60, (_) => 80),
      ]);
      final lows = detectLows(s, span(0, 60));
      expect(lows, hasLength(1));
      expect(lows.single.span, span(10, 25));
      expect(lows.single.lowestMgdl, 55);
      expect(lows.single.lowestAt, at(20));
      expect(lows.single.reachedVeryLow, isFalse);
    });

    test('10 minutes under 70 is not a low', () {
      final s = GlucoseSeries.resolve([
        r(0, 90),
        r(5, 65),
        r(10, 60),
        r(15, 90),
      ]);
      expect(detectLows(s, span(0, 20)), isEmpty);
    });

    test('a gap in the data splits a low', () {
      // 10 min low, a 30-min gap, then 10 min low: neither reaches 15.
      final s = GlucoseSeries.resolve([
        r(0, 60),
        r(5, 60),
        r(40, 60),
        r(45, 60),
        r(50, 90),
      ]);
      final lows = detectLows(s, span(0, 60));
      // The first run covers 0-5 and 5-20 (capped), 20 min, so it counts.
      expect(lows, hasLength(1));
      expect(lows.single.span, span(0, 20));
    });

    test('marks a low that went under 54', () {
      final s = GlucoseSeries.resolve([
        r(0, 65),
        r(5, 50),
        r(10, 60),
        r(15, 80),
      ]);
      final low = detectLows(s, span(0, 20)).single;
      expect(low.reachedVeryLow, isTrue);
      expect(low.lowestMgdl, 50);
    });

    test('uses the person\'s low limit', () {
      final s = GlucoseSeries.resolve(every(5, 0, 30, (_) => 75));
      expect(detectLows(s, span(0, 30)), isEmpty);
      expect(
        detectLows(
          s,
          span(0, 30),
          range: TargetRange.standard.copyWith(low: 80),
        ),
        hasLength(1),
      );
    });
  });

  group('detectRises', () {
    test('a meal-like rise and its recovery', () {
      // Flat 100, up 10 a step to 180 at 40, then down to 100 by 80.
      double v(num m) {
        if (m <= 0) return 100;
        if (m <= 40) return 100 + m * 2.0;
        return 180 - (m - 40) * 2.0;
      }

      final s = GlucoseSeries.resolve(every(5, -30, 120, v));
      final rises = detectRises(s, span(-30, 120));
      expect(rises, hasLength(1));
      final rise = rises.single;
      expect(rise.baselineMgdl, 100);
      expect(rise.span.start, at(0), reason: 'latest lowest reading');
      expect(rise.peakMgdl, 180);
      expect(rise.peakAt, at(40));
      expect(rise.riseMgdl, 80);
      expect(rise.timeToPeak, const Duration(minutes: 40));
      // Back down by half the rise (140) at minute 60.
      expect(rise.span.end, at(60).add(const Duration(milliseconds: 1)));
      expect(rise.isOngoing, isFalse);
    });

    test('a slow drift over more than 90 minutes is not a rise', () {
      // +25 over each 90 minutes: never 30 above the 90-minute low.
      final s = GlucoseSeries.resolve(
        every(5, 0, 300, (m) => 100 + m * 25 / 90),
      );
      expect(detectRises(s, span(0, 300)), isEmpty);
    });

    test('a rise of 29 is not a rise, 30 is', () {
      GlucoseSeries up(double by) =>
          GlucoseSeries.resolve([r(0, 100), r(5, 100 + by), r(10, 100)]);
      expect(detectRises(up(29), span(0, 15)), isEmpty);
      expect(detectRises(up(30), span(0, 15)), hasLength(1));
    });

    test('a rise still going at the end of the data is ongoing', () {
      final s = GlucoseSeries.resolve(every(5, 0, 30, (m) => 100 + m * 3.0));
      final rise = detectRises(s, span(0, 30)).single;
      expect(rise.isOngoing, isTrue);
      expect(rise.peakMgdl, 175);
    });

    test('a gap ends a rise and restarts the baseline', () {
      final s = GlucoseSeries.resolve([
        r(0, 100),
        r(5, 140),
        r(10, 150),
        // 40-min gap; afterwards a high but flat curve.
        r(50, 200),
        r(55, 205),
        r(60, 200),
      ]);
      final rises = detectRises(s, span(0, 70));
      expect(rises, hasLength(1));
      expect(rises.single.peakMgdl, 150);
      expect(rises.single.isOngoing, isFalse);
      expect(
        rises.single.span.end,
        at(10).add(const Duration(milliseconds: 1)),
      );
    });

    test('a rise that levels off ends after an hour without a new peak', () {
      final s = GlucoseSeries.resolve([
        ...every(5, 0, 30, (_) => 100),
        ...every(5, 30, 300, (_) => 160),
      ]);
      final rise = detectRises(s, span(0, 300)).single;
      expect(rise.peakAt, at(30));
      expect(rise.span.end, at(90).add(const Duration(milliseconds: 1)));
      expect(rise.isOngoing, isFalse);
    });

    test('two meals give two rises', () {
      final s = GlucoseSeries.resolve([
        ...every(5, 0, 30, (_) => 100),
        r(30, 150),
        r(35, 160),
        r(40, 110),
        ...every(5, 45, 120, (_) => 105),
        r(120, 170),
        r(125, 120),
      ]);
      final rises = detectRises(s, span(0, 130));
      expect(rises.map((e) => e.peakMgdl), [160, 170]);
      expect(rises[1].baselineMgdl, 105);
    });
  });

  test('events round trip through JSON', () {
    final events = <GlucoseEvent>[
      LowEvent(
        span: span(0, 20),
        lowestMgdl: 52,
        lowestAt: at(5),
        reachedVeryLow: true,
      ),
      RiseEvent(
        span: span(30, 90),
        baselineMgdl: 100,
        peakMgdl: 190,
        peakAt: at(60),
        isOngoing: false,
      ),
    ];
    for (final e in events) {
      final back = GlucoseEvent.fromJson(
        jsonDecode(jsonEncode(e.toJson())) as Map<String, Object?>,
      );
      expect(back, e);
      expect(back.hashCode, e.hashCode);
    }
    expect(
      () => GlucoseEvent.fromJson({'type': 'nope'}),
      throwsFormatException,
    );
  });
}
