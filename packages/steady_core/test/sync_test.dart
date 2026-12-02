import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:steady_core/steady_core.dart';
import 'package:steady_core/testing.dart';
import 'package:test/test.dart';

final _t0 = DateTime.utc(2026, 3, 10, 12);
DateTime _at(int minutes) => _t0.add(Duration(minutes: minutes));

GlucoseReading _r(
  int minute,
  double mgdl, {
  ReadingKind kind = ReadingKind.history,
}) => GlucoseReading(
  time: _at(minute),
  mgdl: mgdl,
  source: SourceId.demo,
  kind: kind,
);

void main() {
  late FakeClock clock;
  late FakeGlucoseSource source;
  late InMemoryGlucoseRepository repo;
  late InMemorySyncStateStore state;
  late GlucoseSync sync;
  late List<TimeRange> changes;

  setUp(() {
    clock = FakeClock(_at(0));
    source = FakeGlucoseSource(id: SourceId.demo);
    repo = InMemoryGlucoseRepository();
    state = InMemorySyncStateStore();
    sync = GlucoseSync(
      source: source,
      repository: repo,
      state: state,
      clock: clock.call,
    );
    changes = [];
    repo.changes.listen(changes.add);
  });

  tearDown(() => sync.stop());

  test(
    'the first sync reaches back two weeks in chunks and sets the cursor',
    () async {
      source.add([
        for (var m = -20 * 24 * 60; m <= 0; m += 5) _r(m, 100 + (m % 50)),
      ]);
      final result = await sync.syncNow();
      expect(result.ok, isTrue);
      expect(result.window.start, _at(-14 * 24 * 60));
      expect(
        result.window.end,
        _at(5),
        reason: 'now plus the clock-skew allowance',
      );
      expect(
        source.fetchCalls,
        hasLength(8),
        reason: '14 days in 2-day chunks, then the skew allowance',
      );
      expect(result.fetched, 14 * 24 * 12 + 1);
      final s = await state.read(SourceId.demo);
      expect(s!.cursor, _at(0));
      expect(s.lastSuccess, _at(0));
      expect(s.lastError, isNull);
      expect((await repo.latest())!.time, _at(0));
    },
  );

  test('later syncs start at the cursor minus the overlap', () async {
    source.add([_r(-10, 110), _r(0, 112)]);
    await sync.syncNow();
    clock.advance(const Duration(hours: 1));
    source.add([_r(30, 120), _r(60, 125)]);
    final result = await sync.syncNow();
    expect(result.window.start, _at(-120));
    expect(source.fetchCalls.last, (_at(-120), _at(65)));
    expect((await state.read(SourceId.demo))!.cursor, _at(60));
  });

  test('syncing the same data again changes nothing', () async {
    source.add([for (var m = -60; m <= 0; m += 5) _r(m, 100.0 + m)]);
    await sync.syncNow();
    await pumpEventQueue();
    final first = changes.length;
    expect(first, greaterThan(0));
    await sync.syncNow();
    await sync.syncNow();
    await pumpEventQueue();
    expect(changes, hasLength(first), reason: 'idempotent');
  });

  test('the overlap picks up readings a source fills in late', () async {
    source.add([_r(-30, 100), _r(0, 104)]);
    await sync.syncNow();
    await pumpEventQueue();
    changes.clear();
    clock.advance(const Duration(minutes: 30));
    source.add([_r(-15, 140)]); // backfilled behind the cursor
    await sync.syncNow();
    await pumpEventQueue();
    expect(changes, hasLength(1));
    expect(changes.single.contains(_at(-15)), isTrue);
    expect(
      changes.single.contains(_at(0)),
      isFalse,
      reason: 'only what changed',
    );
    expect((await repo.range(_at(-60), _at(60))).maxMgdl, 140);
  });

  test(
    'a failure is recorded, keeps the cursor, and clears on success',
    () async {
      source.add([_r(0, 100)]);
      await sync.syncNow();
      clock.advance(const Duration(minutes: 10));
      source.fetchError = const SourceException(
        SourceErrorKind.network,
        'offline',
      );
      final failed = await sync.syncNow();
      expect(failed.ok, isFalse);
      expect(failed.error, isA<SourceException>());
      var s = (await state.read(SourceId.demo))!;
      expect(s.cursor, _at(0));
      expect(s.lastSuccess, _at(0));
      expect(s.lastError, contains('offline'));

      source.fetchError = null;
      clock.advance(const Duration(minutes: 5));
      expect((await sync.syncNow()).ok, isTrue);
      s = (await state.read(SourceId.demo))!;
      expect(s.lastError, isNull);
      expect(s.lastSuccess, _at(15));
    },
  );

  test('calls during a running sync share it', () async {
    final a = sync.syncNow();
    final b = sync.syncNow();
    expect(identical(await a, await b), isTrue);
    expect(source.fetchCalls, hasLength(8));
  });

  test('the first window is limited to what the source can reach', () async {
    final shallow = FakeGlucoseSource(
      id: SourceId.libreLinkUp,
      capabilities: const SourceCapabilities(
        live: true,
        historyDepth: Duration(hours: 12),
      ),
    );
    final s = GlucoseSync(
      source: shallow,
      repository: repo,
      state: state,
      clock: clock.call,
    );
    final result = await s.syncNow();
    expect(result.window.start, _at(-12 * 60));
    expect(shallow.fetchCalls, hasLength(1));
  });

  test('start stores live batches and advances the cursor', () async {
    await sync.start();
    clock.advance(const Duration(minutes: 1));
    source.emitLive([_r(1, 130, kind: ReadingKind.live)]);
    await pumpEventQueue();
    await sync.idle;
    expect((await repo.latest())!.mgdl, 130);
    expect((await state.read(SourceId.demo))!.cursor, _at(1));
    await sync.stop();
    source.emitLive([_r(2, 131, kind: ReadingKind.live)]);
    await pumpEventQueue();
    expect((await repo.latest())!.mgdl, 130, reason: 'stopped');
  });

  test('start with an interval syncs on a timer', () {
    fakeAsync((async) {
      source.add([_r(0, 100)]);
      sync.start(every: const Duration(minutes: 5));
      async.flushMicrotasks();
      expect(source.fetchCalls, hasLength(8));
      async.elapse(const Duration(minutes: 5));
      expect(source.fetchCalls, hasLength(9));
      async.elapse(const Duration(minutes: 10));
      expect(source.fetchCalls, hasLength(11));
      sync.stop();
      async.elapse(const Duration(minutes: 10));
      expect(source.fetchCalls, hasLength(11));
    });
  });

  test('publishes a glance after each change', () async {
    final glance = RecordingGlancePublisher();
    final s = GlucoseSync(
      source: source,
      repository: repo,
      state: state,
      clock: clock.call,
      glance: glance,
      composeGlance: (r) async {
        final latest = await r.latest();
        return GlanceSnapshot(
          generatedAt: clock(),
          readingTime: latest?.time,
          mgdl: latest?.mgdl,
          valueText: latest?.mgdl.round().toString() ?? '--',
          unitLabel: 'mg/dL',
          isStale: false,
          targetLow: 70,
          targetHigh: 180,
        );
      },
    );
    source.add([_r(0, 111)]);
    await s.start();
    await pumpEventQueue();
    expect(glance.published.single.valueText, '111');
    await s.syncNow();
    await pumpEventQueue();
    expect(glance.published, hasLength(1), reason: 'nothing changed');
    await s.stop();
  });

  group('DerivedUpdater', () {
    late InMemoryDerivedCache cache;
    late InMemoryActivityRepository activity;
    late DerivedUpdater updater;
    late List<TimeRange> recomputed;

    setUp(() {
      cache = InMemoryDerivedCache();
      activity = InMemoryActivityRepository();
      recomputed = [];
      updater = DerivedUpdater(
        cache: cache,
        glucose: repo,
        activity: activity,
        recompute: [(range, c) async => recomputed.add(range)],
      )..start();
    });

    tearDown(() => updater.stop());

    test('drops and recomputes only what a glucose change touches', () async {
      final day1 = TimeRange(_at(0), _at(24 * 60));
      final day2 = TimeRange(_at(24 * 60), _at(48 * 60));
      await cache.put(
        DerivedKinds.daySummary,
        'd1',
        covers: day1,
        value: {'v': 1},
      );
      await cache.put(
        DerivedKinds.daySummary,
        'd2',
        covers: day2,
        value: {'v': 2},
      );
      await repo.upsert([_r(30, 150)]);
      await pumpEventQueue();
      await updater.idle;
      expect(await cache.get(DerivedKinds.daySummary, 'd1'), isNull);
      expect(await cache.get(DerivedKinds.daySummary, 'd2'), {'v': 2});
      expect(recomputed.single.contains(_at(30)), isTrue);
    });

    test('reacts to activity changes and to invalidate', () async {
      await activity.upsert([
        ActivitySample(
          start: _at(0),
          end: _at(15),
          kind: ActivitySampleKind.steps,
          value: 500,
        ),
      ]);
      await pumpEventQueue();
      await updater.idle;
      expect(recomputed, hasLength(1));
      await updater.invalidate(TimeRange(_at(100), _at(110)));
      expect(recomputed.last, TimeRange(_at(100), _at(110)));
    });

    test('merges changes that arrive while recomputing', () async {
      final updates = <TimeRange>[];
      updater.updated.listen(updates.add);
      final r0 = TimeRange(_at(0), _at(1));
      final r1 = TimeRange(_at(60), _at(61));
      final r2 = TimeRange(_at(120), _at(121));
      unawaited(updater.invalidate(r0));
      unawaited(updater.invalidate(r1));
      await updater.invalidate(r2);
      await pumpEventQueue();
      expect(recomputed, [r0, r1.union(r2)]);
      expect(updates, recomputed);
    });
  });
}
