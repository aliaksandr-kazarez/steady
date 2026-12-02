import 'package:flutter_test/flutter_test.dart';
import 'package:health/health.dart';
import 'package:source_health/source_health.dart';
import 'package:source_health/testing.dart';
import 'package:steady_core/steady_core.dart';

import 'fixtures.dart';

void main() {
  final from = DateTime.utc(2026, 11, 29, 12);
  final to = DateTime.utc(2026, 11, 30, 12);

  HealthActivityRecord rec(
    ActivitySampleKind kind,
    DateTime start,
    Duration length, {
    double value = 0,
    String id = 'r',
  }) => HealthActivityRecord(
    id: id,
    kind: kind,
    start: start,
    end: start.add(length),
    value: value,
    sourceId: 'app',
  );

  test('recorded steps: hourly totals, empty hours dropped', () {
    final records = [
      for (final p in loadPoints(
        'healthkit_activity.json',
        'steps',
        HealthDataType.STEPS,
      ))
        activityRecordFromPoint(ActivitySampleKind.steps, p),
    ];
    final samples = mapActivityRecords(
      ActivitySampleKind.steps,
      records,
      from: from,
      to: to,
    );
    expect(samples, [
      ActivitySample(
        start: DateTime.utc(2026, 11, 30, 8),
        end: DateTime.utc(2026, 11, 30, 9),
        kind: ActivitySampleKind.steps,
        value: 412,
      ),
    ]);
  });

  test('recorded sleep: a watch and a sleep app make one block', () {
    final records = [
      for (final p in loadPoints(
        'healthkit_activity.json',
        'sleep',
        HealthDataType.SLEEP_ASLEEP,
      ))
        activityRecordFromPoint(ActivitySampleKind.sleep, p),
    ];
    final samples = mapActivityRecords(
      ActivitySampleKind.sleep,
      records,
      from: from,
      to: to,
    );
    expect(samples, [
      ActivitySample(
        start: DateTime.utc(2026, 11, 30),
        end: DateTime.utc(2026, 11, 30, 4),
        kind: ActivitySampleKind.sleep,
        value: 240,
      ),
    ]);
  });

  test('sleep with a wake gap makes two blocks, minutes asleep only', () {
    final night = DateTime.utc(2026, 11, 29, 23);
    final samples = mapActivityRecords(
      ActivitySampleKind.sleep,
      [
        rec(ActivitySampleKind.sleep, night, const Duration(hours: 2)),
        rec(
          ActivitySampleKind.sleep,
          night.add(const Duration(minutes: 150)),
          const Duration(hours: 3),
        ),
        // A shorter stage inside the second block adds nothing.
        rec(
          ActivitySampleKind.sleep,
          night.add(const Duration(minutes: 160)),
          const Duration(minutes: 30),
        ),
      ],
      from: from,
      to: to,
    );
    expect(samples.map((s) => s.value), [120, 180]);
  });

  test('workouts: minutes, same start keeps the longer one', () {
    final start = DateTime.utc(2026, 11, 30, 7);
    final samples = mapActivityRecords(
      ActivitySampleKind.workout,
      [
        rec(ActivitySampleKind.workout, start, const Duration(minutes: 30)),
        rec(ActivitySampleKind.workout, start, const Duration(minutes: 42)),
        rec(
          ActivitySampleKind.workout,
          start.add(const Duration(hours: 3)),
          const Duration(minutes: 20),
        ),
        // Starts outside the window.
        rec(ActivitySampleKind.workout, to, const Duration(minutes: 20)),
      ],
      from: from,
      to: to,
    );
    expect(samples.map((s) => s.value), [42, 20]);
  });

  group('HealthActivitySource', () {
    test('fetches every kind, ordered by start', () async {
      final gateway = FakeHealthGateway(
        activity: [
          rec(
            ActivitySampleKind.steps,
            DateTime.utc(2026, 11, 30, 9),
            const Duration(hours: 1),
            value: 800,
          ),
          rec(
            ActivitySampleKind.sleep,
            DateTime.utc(2026, 11, 30, 1),
            const Duration(hours: 6),
          ),
          rec(
            ActivitySampleKind.workout,
            DateTime.utc(2026, 11, 30, 8),
            const Duration(minutes: 25),
          ),
        ],
      );
      final source = HealthActivitySource(gateway: gateway);
      expect(source.id, SourceId.health);
      final samples = await source.fetch(from, to);
      expect(samples.map((s) => s.kind), [
        ActivitySampleKind.sleep,
        ActivitySampleKind.workout,
        ActivitySampleKind.steps,
      ]);
    });

    test('a kind without access is empty, other errors surface', () async {
      final gateway = FakeHealthGateway()
        ..failure = const SourceException(SourceErrorKind.permissionDenied);
      final source = HealthActivitySource(gateway: gateway);
      expect(await source.fetch(from, to), isEmpty);
      gateway.failure = const SourceException(SourceErrorKind.rateLimited);
      await expectLater(
        source.fetch(from, to),
        throwsA(
          isA<SourceException>().having(
            (e) => e.kind,
            'kind',
            SourceErrorKind.rateLimited,
          ),
        ),
      );
    });
  });
}
