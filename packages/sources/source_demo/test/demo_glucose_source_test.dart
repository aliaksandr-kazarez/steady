import 'package:source_demo/source_demo.dart';
import 'package:steady_core/contracts.dart';
import 'package:steady_core/steady_core.dart';
import 'package:steady_core/testing.dart';
import 'package:test/test.dart';

void main() {
  final now = DateTime.utc(2026, 11, 30, 17, 41, 20);
  final dayAgo = now.subtract(const Duration(days: 1));

  glucoseSourceContract(
    name: 'demo',
    create: () => DemoGlucoseSource(clock: FakeClock(now).call),
    window: TimeRange(dayAgo, now),
    emitLive: (source) => (source as DemoGlucoseSource).tick(),
    dispose: (source) => (source as DemoGlucoseSource).dispose(),
  );

  group('DemoGlucoseSource', () {
    test('is deterministic for a seed and differs between seeds', () async {
      final a = DemoGlucoseSource(clock: FakeClock(now).call, seed: 7);
      final b = DemoGlucoseSource(clock: FakeClock(now).call, seed: 7);
      final c = DemoGlucoseSource(clock: FakeClock(now).call, seed: 8);
      final ra = await a.fetch(dayAgo, now);
      expect(await b.fetch(dayAgo, now), ra);
      expect(await c.fetch(dayAgo, now), isNot(ra));
    });

    test('the same window is the same whenever it is asked for', () async {
      final clock = FakeClock(now);
      final source = DemoGlucoseSource(clock: clock.call);
      final before = await source.fetch(dayAgo, now);
      clock.advance(const Duration(hours: 6));
      expect(await source.fetch(dayAgo, now), before);
    });

    test('history is every five minutes and never from the future', () async {
      final source = DemoGlucoseSource(clock: FakeClock(now).call);
      final readings = await source.fetch(
        now.subtract(const Duration(hours: 1)),
        now.add(const Duration(hours: 1)),
      );
      expect(readings, hasLength(12));
      expect(readings.last.time, DateTime.utc(2026, 11, 30, 17, 40));
      expect(readings.every((r) => r.kind == ReadingKind.history), isTrue);
      for (var i = 1; i < readings.length; i++) {
        expect(
          readings[i].time.difference(readings[i - 1].time),
          const Duration(minutes: 5),
        );
      }
    });

    test(
      'a fortnight looks like glucose: in a plausible band, with meals',
      () async {
        final source = DemoGlucoseSource(clock: FakeClock(now).call);
        final series = GlucoseSeries(
          await source.fetch(now.subtract(const Duration(days: 14)), now),
        );
        expect(series.length, 14 * 288);
        expect(series.minMgdl, greaterThanOrEqualTo(55));
        expect(series.maxMgdl, lessThanOrEqualTo(320));
        expect(series.maxMgdl, greaterThan(150), reason: 'meals raise glucose');
        expect(series.gaps(), isEmpty);
        for (var i = 1; i < series.length; i++) {
          final step = series.readings[i].mgdl - series.readings[i - 1].mgdl;
          expect(step.abs(), lessThan(25), reason: 'no jumps between readings');
        }
      },
    );

    test('tick delivers one live reading per minute', () async {
      final clock = FakeClock(now);
      final source = DemoGlucoseSource(clock: clock.call);
      final batches = <List<GlucoseReading>>[];
      final sub = source.watch().listen(batches.add);
      final first = source.tick();
      expect(source.tick(), isNull, reason: 'same minute');
      clock.advance(const Duration(minutes: 1));
      source.tick();
      await pumpEventQueue();
      expect(batches, hasLength(2));
      expect(first!.kind, ReadingKind.live);
      expect(first.time, DateTime.utc(2026, 11, 30, 17, 41));
      expect(first.mgdl, source.model.valueAt(first.time));
      await sub.cancel();
      await source.dispose();
    });

    test('needs setup until its flow is finished', () async {
      final source = DemoGlucoseSource(
        clock: FakeClock(now).call,
        connected: false,
      );
      expect((await source.status.first).state, SourceState.needsSetup);
      await expectLater(
        source.fetch(dayAgo, now),
        throwsA(isA<SourceException>()),
      );
      final flow = source.createSetupFlow();
      expect(flow.current, isA<SetupInfo>());
      await flow.submit(const SetupContinue());
      expect(flow.current, isA<SetupDone>());
      expect((await source.status.first).state, SourceState.connected);
      expect(await source.fetch(dayAgo, now), isNotEmpty);
    });
  });
}
