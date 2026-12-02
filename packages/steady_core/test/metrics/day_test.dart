import 'dart:convert';

import 'package:steady_core/steady_core.dart';
import 'package:steady_core/testing.dart';
import 'package:test/test.dart';

import 'fixtures.dart';

const h = 60;
const ms1 = Duration(milliseconds: 1);

void main() {
  group('NightSummary', () {
    test('covers local 00:00 to 06:00 with lows and the dawn change', () {
      final s = GlucoseSeries.resolve([
        // Evening before: ignored.
        ...every(5, -2 * h, 0, (_) => 250),
        // 00:00-01:00 at 110, a 20-minute low at 01:00, then 95 until 04:00,
        // then up to 125 by 06:00.
        ...every(5, 0, h, (_) => 110),
        ...every(5, h, h + 20, (_) => 62),
        ...every(5, h + 20, 4 * h, (_) => 95),
        ...every(5, 4 * h, 6 * h + 1, (m) => 95 + (m - 4 * h) / 4),
        // Morning: ignored.
        ...every(5, 6 * h + 5, 8 * h, (_) => 200),
      ]);
      final night = NightSummary.of(s, day0.add(const Duration(hours: 12)));
      expect(night.period, span(0, 6 * h));
      expect(night.stats.coverage, 1);
      expect(night.stats.maxMgdl, lessThan(200));
      expect(night.lows, hasLength(1));
      expect(night.lows.single.span, span(h, h + 20));
      expect(night.timeBelowRange, const Duration(minutes: 20));
      // Last reading before 06:00 is at 05:55: 95 + 115 / 4 = 123.75.
      expect(night.dawnChangeMgdl, closeTo(123.75 - 95, 1e-9));
    });

    test('no reading near 06:00 gives no dawn change', () {
      final s = GlucoseSeries.resolve(every(5, 0, 5 * h, (_) => 100));
      final night = NightSummary.of(s, day0);
      expect(night.dawnChangeMgdl, isNull);
      expect(night.stats.hasData, isTrue);
    });

    test('a night in progress is cut at until', () {
      final s = GlucoseSeries.resolve(every(5, 0, 6 * h, (_) => 100));
      final night = NightSummary.of(s, day0, until: at(2 * h));
      expect(night.period, span(0, 2 * h));
      expect(night.dawnChangeMgdl, isNull);
    });

    test('JSON round trip', () {
      final s = GlucoseSeries.resolve([
        ...every(5, 0, 30, (_) => 60),
        ...every(5, 30, 6 * h, (_) => 100),
      ]);
      final night = NightSummary.of(s, day0);
      final back = NightSummary.fromJson(
        jsonDecode(jsonEncode(night.toJson())) as Map<String, Object?>,
      );
      expect(back, night);
    });
  });

  group('DaySummary', () {
    GlucoseSeries fullDay() => GlucoseSeries.resolve([
      ...every(5, 0, 8 * h, (_) => 100),
      // Breakfast-like rise at 08:00, back by 10:00.
      ...every(5, 8 * h, 9 * h, (m) => 100 + (m - 8 * h) * 1.5),
      ...every(5, 9 * h, 10 * h, (m) => 190 - (m - 9 * h) * 1.5),
      ...every(5, 10 * h, 16 * h, (_) => 100),
      // A 20-minute low at 16:00.
      ...every(5, 16 * h, 16 * h + 20, (_) => 65),
      ...every(5, 16 * h + 20, 24 * h, (_) => 100),
    ]);

    test('a past day is complete and has its events', () {
      final clock = FakeClock(day0.add(const Duration(days: 3)));
      final day = DaySummary.of(fullDay(), at(12 * h), clock: clock.call);
      expect(day.isComplete, isTrue);
      expect(day.key, DaySummary.keyFor(day0));
      expect(day.date, day0);
      expect(day.stats.period, span(0, 24 * h));
      expect(day.stats.coverage, closeTo(1, 1e-9));
      // The breakfast rise, and the way back up from the low.
      expect(day.rises.map((e) => (e.baselineMgdl, e.peakMgdl)), [
        (100, 190),
        (65, 100),
      ]);
      expect(day.rises[1].span.end, at(17 * h + 20).add(ms1));
      expect(day.rises.every((e) => !e.isOngoing), isTrue);
      expect(day.lows, hasLength(1));
      expect(day.lows.single.span.start, at(16 * h));
      expect(day.night.period, span(0, 6 * h));
    });

    test('today is cut at now', () {
      final clock = FakeClock(at(9 * h));
      final day = DaySummary.of(fullDay(), clock.now, clock: clock.call);
      expect(day.isComplete, isFalse);
      expect(day.stats.period, span(0, 9 * h));
      expect(day.lows, isEmpty);
      expect(day.rises.single.isOngoing, isTrue);
    });

    test('a future day is empty', () {
      final clock = FakeClock(at(0));
      final day = DaySummary.of(
        fullDay(),
        day0.add(const Duration(days: 2)),
        clock: clock.call,
      );
      expect(day.stats.hasData, isFalse);
      expect(day.stats.period.isEmpty, isTrue);
    });

    test('keyFor pads to yyyy-MM-dd', () {
      expect(DaySummary.keyFor(DateTime(2026, 3, 7, 23, 59)), '2026-03-07');
      expect(DaySummary.keyFor(DateTime(2026, 12, 25)), '2026-12-25');
    });

    test('JSON round trip', () {
      final clock = FakeClock(day0.add(const Duration(days: 1)));
      final day = DaySummary.of(fullDay(), day0, clock: clock.call);
      final back = DaySummary.fromJson(
        jsonDecode(jsonEncode(day.toJson())) as Map<String, Object?>,
      );
      expect(back, day);
      expect(back.hashCode, day.hashCode);
    });
  });
}
