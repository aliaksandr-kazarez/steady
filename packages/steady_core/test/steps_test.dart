import 'package:steady_core/steady_core.dart';
import 'package:steady_core/testing.dart';
import 'package:test/test.dart';

final _t0 = DateTime.utc(2026, 11, 30, 8);
DateTime _at(int minutes) => _t0.add(Duration(minutes: minutes));

ActivitySample _steps(int startMin, int endMin, double steps) => ActivitySample(
  start: _at(startMin),
  end: _at(endMin),
  kind: ActivitySampleKind.steps,
  value: steps,
);

void main() {
  group('stepsIn', () {
    test('adds whole samples inside the span', () {
      expect(
        stepsIn([
          _steps(0, 60, 600),
          _steps(60, 120, 400),
        ], TimeRange(_at(0), _at(120))),
        1000,
      );
    });

    test('counts a partly covered sample in proportion', () {
      expect(stepsIn([_steps(0, 60, 600)], TimeRange(_at(30), _at(90))), 300);
    });

    test('ignores other kinds and samples outside the span', () {
      final samples = [
        _steps(-60, 0, 500),
        ActivitySample(
          start: _at(0),
          end: _at(60),
          kind: ActivitySampleKind.workout,
          value: 60,
        ),
      ];
      expect(stepsIn(samples, TimeRange(_at(0), _at(60))), 0);
    });

    test('a sample with no length counts when it starts inside', () {
      expect(stepsIn([_steps(10, 10, 50)], TimeRange(_at(0), _at(60))), 50);
    });
  });

  group('StepsImporter', () {
    late FakeStepsSource source;
    late InMemoryActivityRepository activity;
    late InMemoryWorkoutImportStore store;
    // 20 minutes into an hour.
    var now = _at(24 * 60 + 20);

    StepsImporter importer() => StepsImporter(
      source: source,
      activity: activity,
      store: store,
      clock: () => now,
    );

    setUp(() {
      now = _at(24 * 60 + 20);
      source = FakeStepsSource(stored: [_steps(0, 60, 1200)]);
      activity = InMemoryActivityRepository();
      store = InMemoryWorkoutImportStore();
    });

    test('does nothing while off', () async {
      expect((await importer().run()).skipped, isTrue);
      expect(source.reads, isEmpty);
    });

    test('enable asks for steps, then reads two weeks from the hour', () async {
      final r = await importer().enable();
      expect(source.accessRequests, 1);
      expect(r!.added, 1);
      // 14 days before 08:20 is 08:20; the read starts at 08:00.
      expect(source.reads.single.$1, _at(24 * 60 - 14 * 24 * 60));
      expect(source.reads.single.$1.minute, 0);
      final stored = await activity.range(_at(-60), now);
      expect(stored.single.value, 1200);
      expect((await store.read()).enabled, isTrue);
    });

    test('declined access leaves it off', () async {
      source.grant = false;
      expect(await importer().enable(), isNull);
      expect((await store.read()).enabled, isFalse);
    });

    test('an hour read again replaces its total', () async {
      final i = importer();
      source.stored
        ..clear()
        ..add(_steps(24 * 60, 25 * 60, 300));
      await i.enable();
      source.stored
        ..clear()
        ..add(_steps(24 * 60, 25 * 60, 900));
      now = now.add(const Duration(minutes: 30));
      await i.run();
      final stored = await activity.range(_at(0), _at(26 * 60));
      expect(stored.single.value, 900);
      expect(stepsIn(stored, TimeRange(_at(0), _at(26 * 60))), 900);
    });

    test(
      'later runs read from the last run minus two days, on the hour',
      () async {
        final i = importer();
        await i.enable();
        now = now.add(const Duration(days: 3));
        await i.run();
        expect(source.reads.last.$1, _at(24 * 60 - 2 * 24 * 60));
      },
    );

    test('a failed read is reported and keeps the last run', () async {
      final i = importer();
      await i.enable();
      final last = (await store.read()).lastRun;
      source.failure = StateError('offline');
      final r = await i.run();
      expect(r.ok, isFalse);
      expect((await store.read()).lastRun, last);
    });
  });
}
