import 'dart:async';

import 'package:test/test.dart';

import '../model/glucose_reading.dart';
import '../model/time_range.dart';
import '../ports/glucose_source.dart';
import '../ports/setup_flow.dart';

/// The behaviour every [GlucoseSource] must have. Call it from `main()` of
/// a test file in each source package.
///
/// [create] returns a new, connected source that has readings somewhere in
/// [window]. [emitLive], for live-capable sources, makes the source deliver
/// one live batch to its `watch()` listeners. [dispose] releases the source
/// after each test.
void glucoseSourceContract({
  required String name,
  required FutureOr<GlucoseSource> Function() create,
  required TimeRange window,
  FutureOr<void> Function(GlucoseSource source)? emitLive,
  FutureOr<void> Function(GlucoseSource source)? dispose,
}) {
  group('GlucoseSource contract: $name', () {
    late GlucoseSource source;

    setUp(() async => source = await create());
    tearDown(() async => dispose?.call(source));

    void checkReadings(List<GlucoseReading> readings) {
      final seen = <(ReadingKind, int)>{};
      DateTime? previous;
      for (final r in readings) {
        expect(r.time.isUtc, isTrue, reason: 'times are UTC');
        expect(r.source, source.id, reason: 'readings carry the source id');
        expect(r.mgdl.isFinite && r.mgdl > 0, isTrue, reason: 'mg/dL is real');
        if (previous != null) {
          expect(
            r.time.isBefore(previous),
            isFalse,
            reason: 'readings are oldest first',
          );
        }
        previous = r.time;
        expect(
          seen.add((r.kind, r.time.millisecondsSinceEpoch)),
          isTrue,
          reason: 'no two readings share a kind and a time',
        );
      }
    }

    test('has a non-empty id', () {
      expect(source.id.value, isNotEmpty);
    });

    test('status emits the current status to every new listener', () async {
      final first = await source.status.first.timeout(
        const Duration(seconds: 2),
      );
      final second = await source.status.first.timeout(
        const Duration(seconds: 2),
      );
      expect(first.state, SourceState.connected);
      expect(second, first);
    });

    test(
      'fetch returns ascending, unique, UTC readings in the window',
      () async {
        final readings = await source.fetch(window.start, window.end);
        expect(readings, isNotEmpty, reason: 'the test window has data');
        checkReadings(readings);
        for (final r in readings) {
          expect(window.contains(r.time), isTrue, reason: 'from <= time < to');
        }
      },
    );

    test('fetch is idempotent', () async {
      final a = await source.fetch(window.start, window.end);
      final b = await source.fetch(window.start, window.end);
      expect(b, a);
    });

    test('fetch of two halves equals fetch of the whole', () async {
      final whole = await source.fetch(window.start, window.end);
      final mid = whole[whole.length ~/ 2].time;
      final left = await source.fetch(window.start, mid);
      final right = await source.fetch(mid, window.end);
      expect([...left, ...right], whole);
    });

    test('fetch of an empty window returns nothing', () async {
      expect(await source.fetch(window.start, window.start), isEmpty);
    });

    test('watch matches the live capability', () async {
      if (!source.capabilities.live) {
        final batches = await source.watch().toList().timeout(
          const Duration(seconds: 2),
        );
        expect(batches, isEmpty, reason: 'not live: an empty stream');
        return;
      }
      if (emitLive == null) {
        markTestSkipped('no emitLive given for a live source');
        return;
      }
      final next = source.watch().first;
      await emitLive(source);
      final batch = await next.timeout(const Duration(seconds: 2));
      expect(batch, isNotEmpty);
      checkReadings(batch);
    });

    test('createSetupFlow starts at a step that can be answered', () async {
      final flow = source.createSetupFlow();
      expect(flow.current, isNot(isA<SetupDone>()));
      expect(await flow.steps.first, same(flow.current));
      await flow.cancel();
    });

    test(
      'status changes are legal and disconnect ends in needsSetup',
      () async {
        final seen = <SourceStatus>[];
        final sub = source.status.listen(seen.add);
        await source.fetch(window.start, window.end);
        await source.disconnect();
        await pumpEventQueue();
        await sub.cancel();
        expect(seen.last.state, SourceState.needsSetup);
        for (var i = 1; i < seen.length; i++) {
          expect(
            seen[i - 1].canBeFollowedBy(seen[i]),
            isTrue,
            reason: '${seen[i - 1]} may not be followed by ${seen[i]}',
          );
        }
      },
    );
  });
}
