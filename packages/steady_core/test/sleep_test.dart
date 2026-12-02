import 'package:steady_core/steady_core.dart';
import 'package:steady_core/testing.dart';
import 'package:test/test.dart';

final _t0 = DateTime.utc(2026, 11, 29, 22);
DateTime _at(int minutes) => _t0.add(Duration(minutes: minutes));

ActivitySample _sleep(int startMin, int endMin, double asleep) =>
    ActivitySample(
      start: _at(startMin),
      end: _at(endMin),
      kind: ActivitySampleKind.sleep,
      value: asleep,
    );

GlucoseSeries _flat(int fromMin, int toMin, double Function(int m) mgdl) =>
    GlucoseSeries([
      for (var m = fromMin; m < toMin; m += 5)
        GlucoseReading(time: _at(m), mgdl: mgdl(m), source: SourceId.demo),
    ]);

void main() {
  group('sleepBlocks', () {
    test('keeps only sleep, oldest first', () {
      final steps = ActivitySample(
        start: _at(0),
        end: _at(60),
        kind: ActivitySampleKind.steps,
        value: 500,
      );
      final blocks = sleepBlocks([
        _sleep(600, 700, 90),
        steps,
        _sleep(0, 60, 50),
      ]);
      expect(blocks.map((b) => b.start), [_at(0), _at(600)]);
    });

    test('merges overlapping nights from two writers, keeping the larger '
        'time asleep', () {
      final blocks = sleepBlocks([_sleep(0, 420, 380), _sleep(30, 450, 400)]);
      expect(blocks, hasLength(1));
      expect(blocks.single.start, _at(0));
      expect(blocks.single.end, _at(450));
      expect(blocks.single.value, 400);
    });

    test('keeps separate nights apart', () {
      expect(
        sleepBlocks([_sleep(0, 400, 380), _sleep(1440, 1800, 340)]),
        hasLength(2),
      );
    });

    test('drops blocks with no length', () {
      expect(sleepBlocks([_sleep(10, 10, 0)]), isEmpty);
    });
  });

  group('sleepSessions', () {
    // Alex's night as Apple Health wrote it: many stages with short awake
    // gaps, from 01:29 to 07:22 (times as minutes after 22:00).
    final night = [
      _sleep(209, 214, 5),
      _sleep(216, 225, 9),
      _sleep(226, 300, 74),
      _sleep(302, 358, 56),
      _sleep(359, 379, 20),
      _sleep(381, 442, 61),
      _sleep(443, 530, 87),
      _sleep(533, 536, 3),
      _sleep(551, 556, 5),
      _sleep(557, 562, 5),
    ];

    test('joins a night written as many short stages into one session', () {
      final sessions = sleepSessions(night.reversed);
      expect(sessions, hasLength(1));
      final n = sessions.single;
      expect(n.start, _at(209));
      expect(n.end, _at(562));
      expect(n.asleep, const Duration(minutes: 325));
      expect(n.interruptions, 9);
      expect(n.awake, const Duration(minutes: 28));
      expect(n.id, 'sleep-${_at(209).millisecondsSinceEpoch}');
    });

    test('a gap longer than 90 min starts a new session', () {
      final sessions = sleepSessions([
        _sleep(0, 400, 400),
        _sleep(490, 500, 10),
        _sleep(591, 650, 59),
      ]);
      expect(sessions.map((n) => n.blocks.length), [2, 1]);
      expect(sessions.first.interruptions, 1);
      expect(sessions.last.interruptions, 0);
    });

    test('separate nights stay apart, and the gap can be tuned', () {
      final two = [_sleep(0, 400, 380), _sleep(1440, 1800, 340)];
      expect(sleepSessions(two), hasLength(2));
      expect(
        sleepSessions(two, maxGap: const Duration(hours: 24)),
        hasLength(1),
      );
    });

    test('overlapping writers still count once', () {
      final sessions = sleepSessions([
        _sleep(0, 420, 380),
        _sleep(30, 450, 400),
      ]);
      expect(sessions.single.interruptions, 0);
      expect(sessions.single.asleep, const Duration(minutes: 400));
    });

    test('no sleep, no sessions', () {
      expect(sleepSessions(const []), isEmpty);
    });

    test('sessions with the same blocks are equal', () {
      expect(sleepSessions(night), sleepSessions(night.reversed));
    });
  });

  group('SleepGlucose', () {
    test('counts a night of short stages as one night, asleep minutes '
        'summed', () {
      final series = _flat(0, 600, (_) => 110);
      final s = SleepGlucose.of(series, [
        _sleep(0, 100, 100),
        _sleep(110, 300, 190),
      ]);
      expect(s.sessions, hasLength(1));
      expect(s.blocks, hasLength(2));
      expect(s.asleep, const Duration(minutes: 290));
    });

    test('until cuts a session that is still being written', () {
      final series = _flat(0, 600, (_) => 110);
      final s = SleepGlucose.of(series, [
        _sleep(0, 100, 100),
        _sleep(110, 300, 190),
      ], until: _at(105));
      expect(s.sessions.single.blocks, hasLength(1));
    });

    test('averages, ranges and time in range over the blocks', () {
      // 90 until 3 a.m., then 200: a third of the night above range.
      final series = _flat(-60, 600, (m) => m < 300 ? 90 : 200);
      final s = SleepGlucose.of(series, [_sleep(0, 450, 420)]);
      expect(s.asleep, const Duration(minutes: 420));
      expect(s.minMgdl, 90);
      expect(s.maxMgdl, 200);
      expect(s.inRange, closeTo(300 / 450, 0.02));
      expect(s.meanMgdl, closeTo((90 * 300 + 200 * 150) / 450, 2));
      expect(s.hasGlucose, isTrue);
    });

    test('has no glucose without readings', () {
      final s = SleepGlucose.of(GlucoseSeries(const []), [_sleep(0, 60, 50)]);
      expect(s.hasGlucose, isFalse);
      expect(s.inRange, isNull);
      expect(s.blocks, hasLength(1));
    });

    test('stops at until, and leaves out blocks that start after it', () {
      final series = _flat(0, 2000, (_) => 100);
      final s = SleepGlucose.of(series, [
        _sleep(0, 400, 380),
        _sleep(1440, 1800, 340),
      ], until: _at(200));
      expect(s.blocks, hasLength(1));
      expect(s.covered, lessThanOrEqualTo(const Duration(minutes: 200)));
    });
  });

  group('SleepImporter', () {
    late FakeSleepSource source;
    late InMemoryActivityRepository activity;
    late InMemoryWorkoutImportStore store;
    var now = _at(24 * 60);

    SleepImporter importer() => SleepImporter(
      source: source,
      activity: activity,
      store: store,
      clock: () => now,
    );

    setUp(() {
      now = _at(24 * 60);
      source = FakeSleepSource(stored: [_sleep(0, 450, 420)]);
      activity = InMemoryActivityRepository();
      store = InMemoryWorkoutImportStore();
    });

    test('does nothing while off', () async {
      final r = await importer().run();
      expect(r.skipped, isTrue);
      expect(source.reads, isEmpty);
    });

    test('enable asks for access, then stores two weeks of sleep', () async {
      final r = await importer().enable();
      expect(source.accessRequests, 1);
      expect(r!.added, 1);
      expect(source.reads.single.$1, now.subtract(const Duration(days: 14)));
      final stored = await activity.range(_at(-60), now);
      expect(stored.single.kind, ActivitySampleKind.sleep);
      expect((await store.read()).enabled, isTrue);
    });

    test('declined access leaves it off', () async {
      source.grant = false;
      expect(await importer().enable(), isNull);
      expect((await store.read()).enabled, isFalse);
    });

    test('later runs read from the last run minus two days', () async {
      final i = importer();
      await i.enable();
      now = now.add(const Duration(days: 3));
      await i.run();
      expect(
        source.reads.last.$1,
        _at(24 * 60).subtract(const Duration(days: 2)),
      );
    });

    test('a failed read is reported and keeps the last run', () async {
      final i = importer();
      await i.enable();
      final last = (await store.read()).lastRun;
      source.failure = StateError('offline');
      final r = await i.run();
      expect(r.ok, isFalse);
      expect((await store.read()).lastRun, last);
    });

    test('disable turns it off and keeps what was read', () async {
      final i = importer();
      await i.enable();
      await i.disable();
      expect((await store.read()).enabled, isFalse);
      expect(await activity.range(_at(-60), now), hasLength(1));
    });
  });
}
