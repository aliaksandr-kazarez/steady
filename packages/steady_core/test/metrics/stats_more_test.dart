import 'dart:convert';
import 'dart:math' as math;

import 'package:steady_core/steady_core.dart';
import 'package:test/test.dart';

import 'fixtures.dart';

void main() {
  group('GlucoseStats spread', () {
    test('time-weighted SD, CV, GMI, min and max by hand', () {
      // 100 for 10 min, 160 for 5 min: mean 120.
      final s = GlucoseSeries.resolve([r(0, 100), r(10, 160)]);
      final st = GlucoseStats.of(s, span(0, 15));
      expect(st.meanMgdl, closeTo(120, 1e-9));
      // variance = (400 * 10 + 1600 * 5) / 15 = 800
      expect(st.sdMgdl, closeTo(math.sqrt(800), 1e-9));
      expect(st.cvPercent, closeTo(math.sqrt(800) / 120 * 100, 1e-9));
      expect(st.gmiPercent, closeTo(3.31 + 0.02392 * 120, 1e-12));
      expect(st.minMgdl, 100);
      expect(st.maxMgdl, 160);
    });

    test('a flat line has zero SD and CV', () {
      final s = GlucoseSeries.resolve(every(5, 0, 60, (_) => 110));
      final st = GlucoseStats.of(s, span(0, 60));
      expect(st.sdMgdl, 0);
      expect(st.cvPercent, 0);
    });

    test('GMI of 154 mg/dL is about 7.0%', () {
      final s = GlucoseSeries.resolve(every(5, 0, 60, (_) => 154));
      expect(GlucoseStats.of(s, span(0, 60)).gmiPercent, closeTo(6.99, 0.005));
    });

    test('no data: spread figures are null', () {
      final st = GlucoseStats.of(GlucoseSeries.empty, span(0, 60));
      expect(st.sdMgdl, isNull);
      expect(st.cvPercent, isNull);
      expect(st.gmiPercent, isNull);
      expect(st.minMgdl, isNull);
      expect(st.timeBelowRange, Duration.zero);
    });

    test('time in bands sums to the covered time', () {
      final s = GlucoseSeries.resolve([r(0, 60), r(10, 50), r(20, 200)]);
      final st = GlucoseStats.of(s, span(0, 30));
      expect(st.timeInBands[GlucoseBand.low], const Duration(minutes: 10));
      expect(st.timeInBands[GlucoseBand.veryLow], const Duration(minutes: 10));
      expect(st.timeInBands[GlucoseBand.high], const Duration(minutes: 10));
      expect(st.timeInBands[GlucoseBand.inRange], Duration.zero);
      expect(st.timeBelowRange, const Duration(minutes: 20));
      expect(st.covered, const Duration(minutes: 30));
    });
  });

  group('data sufficiency', () {
    GlucoseStats daysOf(int days, {int everyMinutes = 5, int skipEvery = 0}) {
      final readings = <GlucoseReading>[];
      var i = 0;
      for (var m = 0; m < days * 1440; m += everyMinutes) {
        i++;
        if (skipEvery > 0 && i % skipEvery == 0) continue;
        readings.add(r(m, 120));
      }
      return GlucoseStats.of(
        GlucoseSeries(readings),
        TimeRange(at(0), at(days * 1440)),
      );
    }

    test('14 full days is not an early estimate', () {
      final st = daysOf(14);
      expect(st.coverage, closeTo(1, 1e-9));
      expect(st.isEarlyEstimate, isFalse);
    });

    test('13 full days is an early estimate', () {
      expect(daysOf(13).isEarlyEstimate, isTrue);
    });

    test('14 days at 60% wear is an early estimate', () {
      // Readings every 25 min cover 15 of every 25 minutes.
      final st = daysOf(14, everyMinutes: 25);
      expect(st.coverage, closeTo(0.6, 1e-3));
      expect(st.isEarlyEstimate, isTrue);
    });

    test('14 days at 75% wear is enough', () {
      // Readings every 20 min cover 15 of every 20 minutes.
      final st = daysOf(14, everyMinutes: 20);
      expect(st.coverage, closeTo(0.75, 1e-3));
      expect(st.isEarlyEstimate, isFalse);
    });
  });

  test('JSON round trip', () {
    final s = GlucoseSeries.resolve([r(0, 50), r(5, 100), r(10, 300)]);
    final st = GlucoseStats.of(s, span(0, 20));
    final back = GlucoseStats.fromJson(
      jsonDecode(jsonEncode(st.toJson())) as Map<String, Object?>,
    );
    expect(back, st);
    expect(back.hashCode, st.hashCode);
    final empty = GlucoseStats.of(GlucoseSeries.empty, span(0, 20));
    expect(
      GlucoseStats.fromJson(
        jsonDecode(jsonEncode(empty.toJson())) as Map<String, Object?>,
      ),
      empty,
    );
  });
}
