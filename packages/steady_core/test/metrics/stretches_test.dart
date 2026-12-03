import 'package:steady_core/steady_core.dart';
import 'package:test/test.dart';

import 'fixtures.dart';

void main() {
  group('detectStretches', () {
    test('finds a stretch below range and one above very high', () {
      final s = GlucoseSeries.resolve([
        ...every(5, 0, 10, (_) => 90),
        r(10, 65),
        r(15, 58),
        r(20, 66),
        ...every(5, 25, 60, (_) => 120),
        r(60, 260),
        r(65, 290),
        r(70, 270),
        r(75, 255),
        ...every(5, 80, 120, (_) => 150),
      ]);
      final out = detectStretches(s, span(0, 120));
      expect(out, hasLength(2));
      expect(out[0].kind, StretchKind.belowRange);
      expect(out[0].span, span(10, 25));
      expect(out[0].extremeMgdl, 58);
      expect(out[0].extremeAt, at(15));
      expect(out[1].kind, StretchKind.veryHigh);
      expect(out[1].span, span(60, 80));
      expect(out[1].duration, const Duration(minutes: 20));
      expect(out[1].extremeMgdl, 290);
    });

    test('high but not very high, and short stretches, are left out', () {
      final s = GlucoseSeries.resolve([
        ...every(5, 0, 30, (_) => 220),
        r(30, 60),
        r(35, 62),
        ...every(5, 40, 60, (_) => 100),
      ]);
      expect(detectStretches(s, span(0, 60)), isEmpty);
    });

    test('a gap splits a stretch', () {
      final s = GlucoseSeries.resolve([
        r(0, 300),
        r(5, 300),
        r(60, 300),
        r(65, 120),
      ]);
      final out = detectStretches(s, span(0, 70));
      // 0-5 and 5-20 (capped at 15 min): 20 min, then a gap.
      expect(out, hasLength(1));
      expect(out.single.span, span(0, 20));
    });

    test('a switch from low to very high starts a new stretch', () {
      final s = GlucoseSeries.resolve([
        ...every(5, 0, 20, (_) => 60),
        ...every(5, 20, 40, (_) => 300),
        r(40, 100),
      ]);
      final out = detectStretches(s, span(0, 45));
      expect(out.map((e) => e.kind), [
        StretchKind.belowRange,
        StretchKind.veryHigh,
      ]);
    });

    test('follows the target range', () {
      final s = GlucoseSeries.resolve([
        ...every(5, 0, 30, (_) => 75),
        r(30, 100),
      ]);
      const range = TargetRange(veryLow: 54, low: 80, high: 180, veryHigh: 250);
      expect(detectStretches(s, span(0, 35)), isEmpty);
      expect(detectStretches(s, span(0, 35), range: range), hasLength(1));
    });
  });

  group('dayPartStats', () {
    test('splits the day into four parts', () {
      // Night 100, morning 200, afternoon 60, evening empty.
      final s = GlucoseSeries.resolve([
        ...every(5, 0, 360, (_) => 100),
        ...every(5, 360, 720, (_) => 200),
        ...every(5, 720, 1080, (_) => 60),
      ]);
      final parts = dayPartStats(s, span(0, 1440));
      expect(parts.map((p) => p.startHour), [0, 6, 12, 18]);
      expect(parts[0].medianMgdl, 100);
      expect(parts[0].timeInRanges.inRange, 1);
      expect(parts[1].medianMgdl, 200);
      expect(parts[1].timeInRanges.high, 1);
      expect(parts[2].timeInRanges.low, 1);
      expect(parts[3].hasData, isFalse);
      expect(parts[3].medianMgdl, isNull);
      expect(parts[0].covered, const Duration(hours: 6));
    });

    test('folds several days together', () {
      final s = GlucoseSeries.resolve([
        ...every(5, 0, 60, (_) => 100),
        ...every(5, 1440, 1500, (_) => 300),
      ]);
      final night = dayPartStats(s, span(0, 2880)).first;
      // Each run is 55 min plus 15 min the last reading stands for.
      expect(night.covered, const Duration(minutes: 140));
      expect(night.timeInRanges.inRange, 0.5);
      expect(night.timeInRanges.veryHigh, 0.5);
    });

    test('rejects parts that do not divide the day', () {
      expect(
        () => dayPartStats(GlucoseSeries.resolve([]), span(0, 60), hours: 5),
        throwsArgumentError,
      );
    });
  });
}
