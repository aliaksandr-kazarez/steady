import 'package:steady_core/steady_core.dart';
import 'package:test/test.dart';

final t0 = DateTime.utc(2026, 3, 1, 8);
DateTime at(num minutes) => t0.add(Duration(seconds: (minutes * 60).round()));

GlucoseReading history(num minute, double mgdl, {SourceId? source}) =>
    GlucoseReading(
      time: at(minute),
      mgdl: mgdl,
      source: source ?? SourceId.libre3Ble,
    );

GlucoseReading live(num minute, double mgdl, {SourceId? source}) =>
    GlucoseReading(
      time: at(minute),
      mgdl: mgdl,
      kind: ReadingKind.live,
      source: source ?? SourceId.libre3Ble,
    );

List<num> minutes(GlucoseSeries s) => [
  for (final r in s.readings) r.time.difference(t0).inSeconds / 60,
];

void main() {
  group('GlucoseSeries basics', () {
    test('sorts by time and exposes an unmodifiable list', () {
      final s = GlucoseSeries([history(10, 3), history(0, 1), history(5, 2)]);
      expect(s.readings.map((r) => r.mgdl), [1, 2, 3]);
      expect(s.first!.mgdl, 1);
      expect(s.latest!.mgdl, 3);
      expect(() => s.readings.add(history(20, 4)), throwsUnsupportedError);
    });

    test('empty series', () {
      final s = GlucoseSeries(const []);
      expect(s.isEmpty, isTrue);
      expect(s.latest, isNull);
      expect(s.span, isNull);
      expect(s.minMgdl, isNull);
      expect(s.segments(), isEmpty);
      expect(s.rateOfChange().isNaN, isTrue);
      expect(s.currentTrend(), isNull);
      expect(s.window(at(0), at(10)).isEmpty, isTrue);
    });

    test('window is half-open', () {
      final s = GlucoseSeries([
        for (var m = 0; m <= 20; m += 5) history(m, 100),
      ]);
      expect(minutes(s.window(at(5), at(15))), [5, 10]);
      expect(minutes(s.within(TimeRange(at(-5), at(1)))), [0]);
      expect(s.window(at(21), at(30)).isEmpty, isTrue);
      expect(s.window(at(0), at(21)), same(s));
    });

    test('nearest respects the tolerance', () {
      final s = GlucoseSeries([history(0, 100), history(5, 110)]);
      expect(s.nearest(at(2))!.mgdl, 100);
      expect(s.nearest(at(3))!.mgdl, 110);
      expect(s.nearest(at(30)), isNull);
      expect(
        s.nearest(at(30), tolerance: const Duration(minutes: 30))!.mgdl,
        110,
      );
    });

    test('min, max and span', () {
      final s = GlucoseSeries([
        history(0, 90),
        history(5, 180),
        history(10, 70),
      ]);
      expect(s.minMgdl, 70);
      expect(s.maxMgdl, 180);
      expect(s.span!.contains(at(10)), isTrue);
      expect(s.span!.duration, const Duration(minutes: 10, milliseconds: 1));
    });
  });

  group('GlucoseSeries.resolve: history and live', () {
    test('history wins within 90 seconds, live between history stays', () {
      final s = GlucoseSeries.resolve([
        for (var m = 0; m <= 10; m++) live(m, 120),
        history(0, 118),
        history(5, 121),
        history(10, 119),
      ]);
      expect(minutes(s), [0, 2, 3, 5, 7, 8, 10]);
      expect(s.readings.where((r) => r.time == at(5)).single.mgdl, 121);
    });

    test('the 90 second edge is inclusive', () {
      final s = GlucoseSeries.resolve([
        history(5, 100),
        live(3.5, 101),
        live(6.5, 102),
        live(3.4, 103),
        live(6.6, 104),
      ]);
      expect(s.readings.map((r) => r.mgdl), [103, 100, 104]);
    });

    test('a live peak survives history backfill', () {
      // Live shows a short peak at minute 3 between two history points.
      var series = GlucoseSeries.resolve([
        live(0, 140),
        live(1, 150),
        live(2, 170),
        live(3, 196),
        live(4, 168),
        live(5, 150),
      ]);
      expect(series.maxMgdl, 196);
      // History catches up and reports only the five-minute records.
      series = series.merge([history(0, 141), history(5, 149)]);
      expect(series.maxMgdl, 196);
      expect(minutes(series), [0, 2, 3, 5]);
      expect(series.readings.first.kind, ReadingKind.history);
      expect(series.readings[2].kind, ReadingKind.live);
    });

    test('the same source, kind and time collapses to the last given', () {
      final s = GlucoseSeries.resolve([history(0, 100), history(0, 104)]);
      expect(s.readings.single.mgdl, 104);
    });

    test('resolving again changes nothing, whatever the input order', () {
      final raw = [
        for (var m = 0; m <= 30; m++) live(m, 100.0 + m),
        for (var m = 0; m <= 30; m += 5) history(m, 99.0 + m),
        for (var m = 2; m <= 30; m += 5)
          history(m, 80, source: SourceId.health),
      ];
      final once = GlucoseSeries.resolve(raw);
      final twice = GlucoseSeries.resolve(once.readings);
      final reversed = GlucoseSeries.resolve(raw.reversed);
      expect(twice.readings, once.readings);
      expect(reversed.readings, once.readings);
      for (var i = 1; i < once.length; i++) {
        expect(
          once.readings[i].time.isAfter(once.readings[i - 1].time),
          isTrue,
          reason: 'times strictly increase',
        );
      }
    });
  });

  group('GlucoseSeries.resolve: source priority', () {
    test('Bluetooth beats LibreLinkUp beats Health in the same bucket', () {
      final s = GlucoseSeries.resolve([
        history(1, 101, source: SourceId.health),
        history(2, 102, source: SourceId.libreLinkUp),
        history(3, 103, source: SourceId.libre3Ble),
        history(6, 106, source: SourceId.health),
        history(7, 107, source: SourceId.libreLinkUp),
        history(11, 111, source: SourceId.health),
      ]);
      expect(s.readings.map((r) => r.mgdl), [103, 107, 111]);
    });

    test('a lower source fills buckets the better one does not cover', () {
      final s = GlucoseSeries.resolve([
        for (var m = 0; m < 30; m += 5)
          history(m, 100, source: SourceId.health),
        history(10, 150, source: SourceId.libreLinkUp),
        history(15, 155, source: SourceId.libreLinkUp),
      ]);
      expect(s.readings.map((r) => r.source), [
        SourceId.health,
        SourceId.health,
        SourceId.libreLinkUp,
        SourceId.libreLinkUp,
        SourceId.health,
        SourceId.health,
      ]);
    });

    test('unknown sources rank last, in id order', () {
      const a = SourceId('aaa'), b = SourceId('bbb');
      final s = GlucoseSeries.resolve([
        history(1, 1, source: b),
        history(2, 2, source: a),
        history(6, 3, source: b),
        history(7, 4, source: SourceId.demo),
      ]);
      expect(s.readings.map((r) => r.mgdl), [2, 4]);
    });

    test('a custom priority is honoured', () {
      final s = GlucoseSeries.resolve(
        [
          history(1, 101, source: SourceId.health),
          history(2, 102, source: SourceId.libre3Ble),
        ],
        priority: const [SourceId.health, SourceId.libre3Ble],
      );
      expect(s.readings.single.mgdl, 101);
    });
  });

  group('segments and gaps', () {
    test('splits where readings are more than 20 minutes apart', () {
      final s = GlucoseSeries([
        history(0, 100),
        history(5, 100),
        history(25, 100),
        history(46, 100),
        history(50, 100),
      ]);
      final parts = s.segments();
      expect(parts.map(minutes), [
        [0, 5, 25],
        [46, 50],
      ]);
      expect(s.gaps(), [TimeRange(at(25), at(46))]);
      expect(s.segments(maxGap: const Duration(minutes: 30)), hasLength(1));
    });

    test('a single reading is one segment', () {
      expect(GlucoseSeries([history(0, 100)]).segments(), hasLength(1));
    });
  });

  group('resample', () {
    test('keeps the low and the high of each bucket in time order', () {
      final s = GlucoseSeries([
        for (var m = 0; m < 30; m++)
          history(m, m == 4 ? 200 : (m == 9 ? 60 : (m == 20 ? 150 : 100))),
      ]);
      final r = s.resample(const Duration(minutes: 15));
      expect(r.readings.map((x) => x.mgdl), [200, 60, 100, 150]);
      expect(r.maxMgdl, s.maxMgdl);
      expect(r.minMgdl, s.minMgdl);
    });

    test('a flat bucket keeps one reading; small series are untouched', () {
      final flat = GlucoseSeries([
        for (var m = 0; m < 15; m++) history(m, 100),
      ]);
      expect(flat.resample(const Duration(minutes: 15)).length, 1);
      final small = GlucoseSeries([history(0, 1), history(1, 2)]);
      expect(small.resample(const Duration(hours: 1)), same(small));
    });
  });

  group('rate of change and trend', () {
    test('least-squares slope over the last 15 minutes', () {
      final s = GlucoseSeries([
        history(-30, 500),
        for (var m = 0; m <= 15; m += 5) history(m, 100.0 + 1.5 * m),
      ]);
      expect(s.rateOfChange(), closeTo(1.5, 1e-9));
      expect(s.currentTrend(), Trend.rising);
    });

    test('the reported trend of the latest reading wins', () {
      final s = GlucoseSeries([
        history(0, 100),
        history(5, 130).copyWith(trend: () => Trend.flat),
      ]);
      expect(s.currentTrend(), Trend.flat);
    });

    test('one reading in the span gives no trend', () {
      final s = GlucoseSeries([history(0, 100), history(60, 130)]);
      expect(s.rateOfChange().isNaN, isTrue);
      expect(s.currentTrend(), isNull);
    });
  });
}
