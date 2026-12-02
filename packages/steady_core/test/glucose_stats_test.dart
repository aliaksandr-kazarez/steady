import 'package:steady_core/steady_core.dart';
import 'package:steady_core/testing.dart';
import 'package:test/test.dart';

final t0 = DateTime.utc(2026, 3, 1);
DateTime at(num minutes) => t0.add(Duration(seconds: (minutes * 60).round()));

GlucoseReading r(num minute, double mgdl, {ReadingKind? kind}) =>
    GlucoseReading(
      time: at(minute),
      mgdl: mgdl,
      kind: kind ?? ReadingKind.history,
      source: SourceId.libre3Ble,
    );

GlucoseSeries series(List<GlucoseReading> readings) =>
    GlucoseSeries.resolve(readings);

TimeRange minutesRange(num from, num to) => TimeRange(at(from), at(to));

void main() {
  group('GlucoseStats.of', () {
    test('steady five-minute readings: plain mean and full coverage', () {
      // 100, 110, 120, 130 every 5 min over the 20 minutes they cover.
      final s = series([r(0, 100), r(5, 110), r(10, 120), r(15, 130)]);
      final stats = GlucoseStats.of(s, minutesRange(0, 20));
      expect(stats.meanMgdl, closeTo(115, 1e-9));
      expect(stats.readingCount, 4);
      expect(stats.covered, const Duration(minutes: 20));
      expect(stats.coverage, 1);
      expect(stats.timeInRanges.inRange, 1);
      expect(stats.hasData, isTrue);
    });

    test('weighs each reading by the time to the next one', () {
      // 100 holds for 10 min, 200 for 5 min (to the period end).
      final s = series([r(0, 100), r(10, 200)]);
      final stats = GlucoseStats.of(s, minutesRange(0, 15));
      // (100 * 10 + 200 * 5) / 15
      expect(stats.meanMgdl, closeTo(2000 / 15, 1e-9));
      expect(stats.timeInRanges.inRange, closeTo(10 / 15, 1e-12));
      expect(stats.timeInRanges.high, closeTo(5 / 15, 1e-12));
    });

    test('one-minute live values do not outweigh five-minute history', () {
      // 0-10 min: history 100 every 5 min. 10-15 min: live 200 every 1 min.
      final s = series([
        r(0, 100),
        r(5, 100),
        for (var m = 10; m < 15; m++) r(m, 200, kind: ReadingKind.live),
      ]);
      final stats = GlucoseStats.of(s, minutesRange(0, 15));
      expect(stats.readingCount, 7);
      // Two thirds of the time at 100, one third at 200, not 5 of 7 readings.
      expect(stats.meanMgdl, closeTo(2000 / 15, 1e-9));
      expect(stats.timeInRanges.high, closeTo(1 / 3, 1e-12));
    });

    test('caps a reading at 15 minutes, so a gap counts as no data', () {
      // 100 at 0, then nothing until 60, then 200 until the end at 75.
      final s = series([r(0, 100), r(60, 200)]);
      final stats = GlucoseStats.of(s, minutesRange(0, 75));
      expect(stats.covered, const Duration(minutes: 30));
      expect(stats.coverage, closeTo(30 / 75, 1e-12));
      expect(stats.meanMgdl, closeTo(150, 1e-9));
      expect(stats.timeInRanges.inRange, closeTo(0.5, 1e-12));
      expect(stats.timeInRanges.high, closeTo(0.5, 1e-12));
    });

    test('a single reading covers up to 15 minutes', () {
      final s = series([r(10, 90)]);
      final stats = GlucoseStats.of(s, minutesRange(0, 60));
      expect(stats.readingCount, 1);
      expect(stats.covered, const Duration(minutes: 15));
      expect(stats.meanMgdl, 90);
      expect(stats.timeInRanges.inRange, 1);
    });

    test('a single reading near the end covers only up to the end', () {
      final s = series([r(58, 90)]);
      final stats = GlucoseStats.of(s, minutesRange(0, 60));
      expect(stats.covered, const Duration(minutes: 2));
      expect(stats.meanMgdl, 90);
    });

    test('a reading just before the start covers the first minutes', () {
      // 300 at -3 holds until 0+2 (next reading); only 2 min fall inside.
      final s = series([r(-3, 300), r(2, 100)]);
      final stats = GlucoseStats.of(s, minutesRange(0, 12));
      expect(stats.readingCount, 1, reason: 'only readings inside count');
      expect(stats.covered, const Duration(minutes: 12));
      // (300 * 2 + 100 * 10) / 12
      expect(stats.meanMgdl, closeTo(1600 / 12, 1e-9));
      expect(stats.timeInRanges.veryHigh, closeTo(2 / 12, 1e-12));
    });

    test('a reading long before the start covers nothing', () {
      final s = series([r(-30, 300), r(5, 100)]);
      final stats = GlucoseStats.of(s, minutesRange(0, 10));
      expect(stats.covered, const Duration(minutes: 5));
      expect(stats.meanMgdl, 100);
    });

    test('readings after the period are ignored but cut the last weight', () {
      final s = series([r(0, 100), r(5, 200), r(10, 300)]);
      final stats = GlucoseStats.of(s, minutesRange(0, 7));
      expect(stats.readingCount, 2);
      expect(stats.covered, const Duration(minutes: 7));
      expect(stats.meanMgdl, closeTo((100 * 5 + 200 * 2) / 7, 1e-9));
    });

    test('splits time across all five bands with the standard limits', () {
      // Each value holds 5 min; the bands are <54, 54-69, 70-180,
      // 181-250, >250.
      final s = series([
        r(0, 50),
        r(5, 54),
        r(10, 69),
        r(15, 70),
        r(20, 180),
        r(25, 181),
        r(30, 250),
        r(35, 251),
      ]);
      final stats = GlucoseStats.of(s, minutesRange(0, 40));
      final tir = stats.timeInRanges;
      expect(tir.veryLow, closeTo(1 / 8, 1e-12));
      expect(tir.low, closeTo(2 / 8, 1e-12));
      expect(tir.inRange, closeTo(2 / 8, 1e-12));
      expect(tir.high, closeTo(2 / 8, 1e-12));
      expect(tir.veryHigh, closeTo(1 / 8, 1e-12));
      expect(tir.belowRange, closeTo(3 / 8, 1e-12));
      expect(tir.aboveRange, closeTo(3 / 8, 1e-12));
      expect(
        tir.veryLow + tir.low + tir.inRange + tir.high + tir.veryHigh,
        closeTo(1, 1e-12),
      );
      for (final band in GlucoseBand.values) {
        expect(tir.of(band), isNonNegative);
      }
      expect(tir.of(GlucoseBand.inRange), tir.inRange);
    });

    test('uses the person\'s own target range', () {
      final s = series([r(0, 150), r(5, 100)]);
      final stats = GlucoseStats.of(
        s,
        minutesRange(0, 10),
        range: TargetRange.standard.copyWith(high: 140),
      );
      expect(stats.timeInRanges.inRange, closeTo(0.5, 1e-12));
      expect(stats.timeInRanges.high, closeTo(0.5, 1e-12));
    });

    test('no readings: no mean, zero bands, zero coverage', () {
      final stats = GlucoseStats.of(GlucoseSeries.empty, minutesRange(0, 60));
      expect(stats.hasData, isFalse);
      expect(stats.meanMgdl, isNull);
      expect(stats.timeInRanges, TimeInRanges.zero);
      expect(stats.coverage, 0);
      expect(stats.readingCount, 0);
    });

    test('readings only outside the period count as no data', () {
      final s = series([r(-60, 100), r(120, 100)]);
      final stats = GlucoseStats.of(s, minutesRange(0, 60));
      expect(stats.hasData, isFalse);
      expect(stats.meanMgdl, isNull);
    });

    test('an empty period has no data and zero coverage', () {
      final s = series([r(0, 100)]);
      final stats = GlucoseStats.of(s, minutesRange(0, 0));
      expect(stats.hasData, isFalse);
      expect(stats.coverage, 0);
    });

    test('duplicate times do not double count', () {
      // The plain constructor keeps duplicates; the first gets no weight.
      final s = GlucoseSeries([r(0, 300), r(0, 100), r(5, 100)]);
      final stats = GlucoseStats.of(s, minutesRange(0, 10));
      expect(stats.covered, const Duration(minutes: 10));
      expect(stats.meanMgdl, 100);
    });

    test('value equality', () {
      final s = series([r(0, 100), r(5, 200)]);
      expect(
        GlucoseStats.of(s, minutesRange(0, 10)),
        GlucoseStats.of(s, minutesRange(0, 10)),
      );
    });
  });

  group('days', () {
    test('localDay runs from local midnight to the next one', () {
      final day = localDay(DateTime(2026, 3, 1, 15, 30));
      expect(day.start, DateTime(2026, 3, 1).toUtc());
      expect(day.end, DateTime(2026, 3, 2).toUtc());
    });

    test('localDay follows the local clock on any day of the year', () {
      // Under a zone with daylight saving (try TZ=America/New_York) this
      // includes a 23-hour and a 25-hour day.
      for (var d = DateTime(2026, 1, 1); d.year == 2026;) {
        final day = localDay(d.add(const Duration(hours: 12)));
        final start = day.start.toLocal(), end = day.end.toLocal();
        expect((start.hour, start.minute), (0, 0));
        expect((end.hour, end.minute), (0, 0));
        expect(end.day != start.day, isTrue);
        expect(day.duration.inHours, inInclusiveRange(23, 25));
        d = DateTime(d.year, d.month, d.day + 1);
      }
    });

    test('a 23-hour day (spring forward) is fully covered by its data', () {
      // A DST day expressed as an explicit 23-hour period: readings every
      // 5 minutes across it must give coverage 1, not 23/24.
      final period = TimeRange(t0, t0.add(const Duration(hours: 23)));
      final s = series([for (var m = 0; m < 23 * 60; m += 5) r(m, 120)]);
      final stats = GlucoseStats.of(s, period);
      expect(stats.coverage, 1);
      expect(stats.meanMgdl, 120);
    });

    test('todayStats covers midnight to now and ignores yesterday', () {
      final midnight = DateTime(2026, 3, 1);
      final clock = FakeClock(midnight.add(const Duration(hours: 1)));
      DateTime local(int minutes) => midnight.add(Duration(minutes: minutes));
      final s = GlucoseSeries.resolve([
        // Yesterday evening, high; the 23:40 reading ends before midnight.
        GlucoseReading(time: local(-20), mgdl: 260, source: SourceId.demo),
        for (var m = 0; m < 60; m += 5)
          GlucoseReading(
            time: local(m),
            mgdl: m < 30 ? 100 : 200,
            source: SourceId.demo,
          ),
        // A reading after "now" is not part of today so far.
        GlucoseReading(time: local(90), mgdl: 40, source: SourceId.demo),
      ]);
      final stats = todayStats(s, clock: clock.call);
      expect(stats.period, TimeRange(midnight, clock.now));
      expect(stats.readingCount, 12);
      expect(stats.coverage, 1);
      expect(stats.meanMgdl, closeTo(150, 1e-9));
      expect(stats.timeInRanges.inRange, closeTo(0.5, 1e-12));
      expect(stats.timeInRanges.high, closeTo(0.5, 1e-12));
      expect(stats.timeInRanges.veryHigh, 0);
      expect(stats.timeInRanges.veryLow, 0);
    });

    test('todayStats right after midnight has no data yet', () {
      final midnight = DateTime(2026, 3, 1);
      final clock = FakeClock(midnight);
      final s = GlucoseSeries.resolve([
        GlucoseReading(
          time: midnight.subtract(const Duration(minutes: 1)),
          mgdl: 100,
          source: SourceId.demo,
        ),
      ]);
      final stats = todayStats(s, clock: clock.call);
      expect(stats.hasData, isFalse);
      expect(stats.meanMgdl, isNull);
    });
  });
}
