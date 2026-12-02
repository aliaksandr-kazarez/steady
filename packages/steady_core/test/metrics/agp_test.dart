import 'dart:math' as math;

import 'package:steady_core/steady_core.dart';
import 'package:test/test.dart';

import 'fixtures.dart';

/// Reference: nearest-rank percentile of a plain list (each value counted
/// once), the definition the weighted one reduces to for equal weights.
double nearestRank(List<double> values, num p) {
  final sorted = [...values]..sort();
  final rank = math.max(1, (p / 100 * sorted.length).ceil());
  return sorted[rank - 1];
}

void main() {
  test('folds days by local time of day and matches the reference', () {
    // 14 days, a reading every 5 min. Value depends on the day and the
    // time, so each 15-min bin holds 14 x 3 distinct values.
    final rnd = math.Random(7);
    final readings = <GlucoseReading>[];
    for (var d = 0; d < 14; d++) {
      for (var m = 0; m < 1440; m += 5) {
        readings.add(r(d * 1440 + m, 80 + rnd.nextInt(150).toDouble()));
      }
    }
    final period = TimeRange(at(0), at(14 * 1440));
    final agp = AgpProfile.of(GlucoseSeries(readings), period, smooth: false);
    expect(agp.bins, hasLength(96));
    expect(agp.isEmpty, isFalse);
    for (var b = 0; b < 96; b++) {
      final values = [
        for (final x in readings)
          if ((x.time.toLocal().hour * 60 + x.time.toLocal().minute) ~/ 15 == b)
            x.mgdl,
      ];
      expect(values, hasLength(42));
      final bin = agp.bins[b]!;
      expect(bin.minuteOfDay, b * 15);
      expect(bin.covered, const Duration(minutes: 14 * 15));
      expect(bin.p5, nearestRank(values, 5));
      expect(bin.p25, nearestRank(values, 25));
      expect(bin.p50, nearestRank(values, 50));
      expect(bin.p75, nearestRank(values, 75));
      expect(bin.p95, nearestRank(values, 95));
      expect(bin.p5 <= bin.p25 && bin.p25 <= bin.p50, isTrue);
      expect(bin.p50 <= bin.p75 && bin.p75 <= bin.p95, isTrue);
    }
  });

  test('percentiles are time-weighted, not per reading', () {
    // One bin: 100 holds 10 min (history), then five 1-min live values of
    // 200. Half the readings but two thirds of the time are at 100.
    final s = GlucoseSeries.resolve([
      r(0, 100),
      for (var m = 10; m < 15; m++) r(m, 200, kind: ReadingKind.live),
    ]);
    final agp = AgpProfile.of(s, span(0, 15), smooth: false);
    final bin = agp.bins[0]!;
    expect(bin.p50, 100);
    expect(bin.p75, 200);
  });

  test('bins without data are null, smoothing skips them', () {
    // Data only in the 00:00 and 00:15 bins.
    final s = GlucoseSeries.resolve([r(0, 100), r(15, 200)]);
    final agp = AgpProfile.of(s, span(0, 1440));
    expect(agp.bins[2], isNull);
    expect(agp.bins[95], isNull);
    // Bin 0: (2 x 100 + 1 x 200) / 3; bin 1: (1 x 100 + 2 x 200) / 3.
    expect(agp.bins[0]!.p50, closeTo(400 / 3, 1e-9));
    expect(agp.bins[1]!.p50, closeTo(500 / 3, 1e-9));
  });

  test('smoothing wraps around midnight', () {
    final s = GlucoseSeries.resolve([r(0, 100), r(1425, 160)]);
    final agp = AgpProfile.of(s, span(0, 1440));
    // Bin 0 neighbours bin 95 (23:45).
    expect(agp.bins[0]!.p50, closeTo((2 * 100 + 160) / 3, 1e-9));
    expect(agp.bins[95]!.p50, closeTo((2 * 160 + 100) / 3, 1e-9));
  });

  test('no data gives an empty profile', () {
    final agp = AgpProfile.of(GlucoseSeries.empty, span(0, 1440));
    expect(agp.isEmpty, isTrue);
    expect(agp.bins, hasLength(96));
  });

  test('rejects a bin width that does not divide the day', () {
    expect(
      () => AgpProfile.of(
        GlucoseSeries.empty,
        span(0, 1),
        binWidth: const Duration(minutes: 7),
      ),
      throwsArgumentError,
    );
  });
}
