import 'package:steady_core/steady_core.dart';
import 'package:steady_core/testing.dart';
import 'package:test/test.dart';

final _t0 = DateTime.utc(2026, 3, 10, 12);
DateTime _at(int minutes) => _t0.add(Duration(minutes: minutes));

ImportedWorkout _w(
  String id,
  int startMin,
  int minutes, {
  ActivityKind kind = ActivityKind.run,
  String sourceId = 'com.apple.health',
}) => ImportedWorkout(
  id: id,
  start: _at(startMin),
  end: _at(startMin + minutes),
  kind: kind,
  sourceId: sourceId,
);

ActivityEntry _manual(String id, int startMin, int minutes) => ActivityEntry(
  id: id,
  time: _at(startMin),
  utcOffset: Duration.zero,
  kind: ActivityKind.walk,
  duration: Duration(minutes: minutes),
);

Duration _zero(DateTime _) => Duration.zero;

void main() {
  group('planWorkoutImport', () {
    test('turns workouts into health activity entries, oldest first', () {
      final plan = planWorkoutImport(
        workouts: [
          _w('b', 300, 45, kind: ActivityKind.cycle),
          _w('a', 0, 30),
        ],
        existing: const [],
        handled: const {},
        utcOffsetAt: (_) => const Duration(hours: 2),
      );
      expect(plan.add, [
        ActivityEntry(
          id: 'workout-a',
          time: _at(0),
          utcOffset: const Duration(hours: 2),
          kind: ActivityKind.run,
          duration: const Duration(minutes: 30),
          origin: EntryOrigin.health,
        ),
        ActivityEntry(
          id: 'workout-b',
          time: _at(300),
          utcOffset: const Duration(hours: 2),
          kind: ActivityKind.cycle,
          duration: const Duration(minutes: 45),
          origin: EntryOrigin.health,
        ),
      ]);
      expect(plan.handled, {'a': _at(0), 'b': _at(300)});
    });

    test('defaults the offset to the local zone at the workout start', () {
      final plan = planWorkoutImport(
        workouts: [_w('a', 0, 30)],
        existing: const [],
        handled: const {},
      );
      expect(plan.add.single.utcOffset, _at(0).toLocal().timeZoneOffset);
    });

    test('skips handled workouts, so deleted imports stay deleted', () {
      final plan = planWorkoutImport(
        workouts: [_w('a', 0, 30), _w('b', 300, 30)],
        existing: const [],
        handled: {'a': _at(0)},
        utcOffsetAt: _zero,
      );
      expect(plan.add.map((e) => e.id), ['workout-b']);
      expect(plan.handled.keys, ['b']);
    });

    test('drops short or empty workouts without remembering them', () {
      final plan = planWorkoutImport(
        workouts: [_w('short', 0, 4), _w('empty', 60, 0), _w('ok', 120, 5)],
        existing: const [],
        handled: const {},
        utcOffsetAt: _zero,
      );
      expect(plan.add.map((e) => e.id), ['workout-ok']);
      expect(plan.handled.keys, ['ok']);
    });

    test('one session recorded by two apps counts once, the longer', () {
      final plan = planWorkoutImport(
        workouts: [
          _w('watch', 0, 40, sourceId: 'watch'),
          _w('app', 3, 45, sourceId: 'strava'),
        ],
        existing: const [],
        handled: const {},
        utcOffsetAt: _zero,
      );
      expect(plan.add.single.id, 'workout-app');
      expect(plan.add.single.duration, const Duration(minutes: 45));
      expect(plan.handled.keys, unorderedEquals(['watch', 'app']));
    });

    test('a late start that overlaps most of a session is the same one', () {
      final plan = planWorkoutImport(
        workouts: [_w('a', 0, 60), _w('b', 20, 30)],
        existing: const [],
        handled: const {},
        utcOffsetAt: _zero,
      );
      expect(plan.add.map((e) => e.id), ['workout-a']);
    });

    test('back-to-back sessions are both kept', () {
      final plan = planWorkoutImport(
        workouts: [_w('run', 0, 30), _w('walk', 30, 20)],
        existing: const [],
        handled: const {},
        utcOffsetAt: _zero,
      );
      expect(plan.add.map((e) => e.id), ['workout-run', 'workout-walk']);
    });

    test('a session already logged by hand is skipped and remembered', () {
      final plan = planWorkoutImport(
        workouts: [_w('a', 5, 30), _w('b', 300, 30)],
        existing: [
          _manual('m', 0, 30),
          MealEntry(
            id: 'meal',
            time: _at(300),
            utcOffset: Duration.zero,
            title: 'Lunch',
          ),
        ],
        handled: const {},
        utcOffsetAt: _zero,
      );
      expect(plan.add.map((e) => e.id), ['workout-b']);
      expect(plan.handled.keys, unorderedEquals(['a', 'b']));
    });
  });

  group('WorkoutImporter', () {
    late FakeClock clock;
    late FakeWorkoutSource source;
    late InMemoryLogRepository logs;
    late InMemoryWorkoutImportStore store;
    late WorkoutImporter importer;

    setUp(() {
      clock = FakeClock(_at(0));
      source = FakeWorkoutSource();
      logs = InMemoryLogRepository();
      store = InMemoryWorkoutImportStore();
      importer = WorkoutImporter(
        source: source,
        logs: logs,
        store: store,
        clock: clock.call,
        utcOffsetAt: _zero,
      );
    });

    Future<List<String>> ids() async => [
      for (final e in await logs.range(_at(-30 * 1440), _at(40 * 1440))) e.id,
    ];

    test('does nothing while off', () async {
      source.stored.add(_w('a', -60, 30));
      final r = await importer.run();
      expect(r.skipped, isTrue);
      expect(source.reads, isEmpty);
      expect(await ids(), isEmpty);
    });

    test('enable asks for access, turns on and imports two weeks', () async {
      source.stored.addAll([
        _w('old', -15 * 1440, 30),
        _w('a', -3 * 1440, 30),
        _w('b', -60, 30),
      ]);
      expect((await importer.enable())?.added, 2);
      expect(source.accessRequests, 1);
      expect(source.reads.single, (_at(-14 * 1440), _at(0)));
      expect(await ids(), ['workout-a', 'workout-b']);
      final s = await store.read();
      expect(s.enabled, isTrue);
      expect(s.lastRun, _at(0));
      expect(s.handled.keys, unorderedEquals(['a', 'b']));
    });

    test('a declined sheet leaves the import off', () async {
      source.grant = false;
      expect(await importer.enable(), isNull);
      expect((await store.read()).enabled, isFalse);
      expect(source.reads, isEmpty);
    });

    test('later runs read from the last run minus the overlap', () async {
      await importer.enable();
      clock.advance(const Duration(days: 5));
      source.stored.add(_w('late', 3 * 1440, 40));
      final r = await importer.run();
      expect(r.added, 1);
      expect(source.reads.last.$1, _at(-2 * 1440));
      expect(await ids(), ['workout-late']);
    });

    test('running again adds nothing new', () async {
      source.stored.add(_w('a', -60, 30));
      await importer.enable();
      final r = await importer.run();
      expect(r.added, 0);
      expect(await ids(), ['workout-a']);
    });

    test('a deleted or edited import is not brought back', () async {
      source.stored.addAll([_w('a', -120, 30), _w('b', -60, 30)]);
      await importer.enable();
      await logs.delete('workout-a');
      final b = (await logs.byId('workout-b'))! as ActivityEntry;
      await logs.save(b.copyWith(kind: ActivityKind.yoga));
      await importer.run();
      expect(await ids(), ['workout-b']);
      expect(
        ((await logs.byId('workout-b'))! as ActivityEntry).kind,
        ActivityKind.yoga,
      );
    });

    test('a workout that matches one already logged is skipped', () async {
      await logs.save(_manual('mine', -65, 30));
      source.stored.add(_w('a', -60, 30));
      await importer.enable();
      expect(await ids(), ['mine']);
    });

    test(
      'a source error keeps the last run, so the window is retried',
      () async {
        await importer.enable();
        clock.advance(const Duration(days: 1));
        source.failure = const SourceException(SourceErrorKind.unknown);
        final r = await importer.run();
        expect(r.ok, isFalse);
        expect((await store.read()).lastRun, _at(0));
      },
    );

    test('disable stops imports and keeps entries', () async {
      source.stored.add(_w('a', -60, 30));
      await importer.enable();
      await importer.disable();
      source.stored.add(_w('b', -30, 20));
      expect((await importer.run()).skipped, isTrue);
      expect(await ids(), ['workout-a']);
    });

    test('forgets handled ids once they are past every read window', () async {
      source.stored.add(_w('a', -60, 30));
      await importer.enable();
      clock.advance(const Duration(days: 31));
      await importer.run();
      expect((await store.read()).handled, isEmpty);
    });

    test('concurrent runs share one read', () async {
      await store.write(WorkoutImportState(enabled: true));
      await Future.wait([importer.run(), importer.run()]);
      expect(source.reads, hasLength(1));
    });
  });
}
