import 'package:flutter_test/flutter_test.dart';
import 'package:health/health.dart';
import 'package:source_health/source_health.dart';
import 'package:source_health/testing.dart';
import 'package:steady_core/steady_core.dart';

import 'fixtures.dart';

void main() {
  final from = DateTime.utc(2026, 11, 29, 12);
  final to = DateTime.utc(2026, 11, 30, 12);

  HealthActivityRecord workout(
    String id,
    DateTime start,
    Duration length, {
    String? type = 'RUNNING',
    ActivitySampleKind kind = ActivitySampleKind.workout,
  }) => HealthActivityRecord(
    id: id,
    kind: kind,
    start: start,
    end: start.add(length),
    value: 0,
    sourceId: 'app',
    workoutType: type,
  );

  test('recorded HealthKit workouts keep their type and times', () {
    final records = [
      for (final p in loadPoints(
        'healthkit_activity.json',
        'workouts',
        HealthDataType.WORKOUT,
      ))
        activityRecordFromPoint(ActivitySampleKind.workout, p),
    ];
    expect(records.map((r) => r.workoutType), [
      'RUNNING',
      'TRADITIONAL_STRENGTH_TRAINING',
    ]);
    final workouts = importedWorkouts(
      records,
      from: DateTime.utc(2026, 11, 30),
      to: DateTime.utc(2026, 12, 1),
    );
    expect(workouts, [
      ImportedWorkout(
        id: 'w-run',
        start: DateTime.fromMillisecondsSinceEpoch(1796025600000),
        end: DateTime.fromMillisecondsSinceEpoch(1796027700000),
        kind: ActivityKind.run,
        sourceId: 'com.apple.health.watch',
      ),
      ImportedWorkout(
        id: 'w-gym',
        start: DateTime.fromMillisecondsSinceEpoch(1796040000000),
        end: DateTime.fromMillisecondsSinceEpoch(1796042700000),
        kind: ActivityKind.strength,
        sourceId: 'com.example.gym',
      ),
    ]);
  });

  test('workout types map to Steady activity kinds', () {
    const expected = {
      'WALKING': ActivityKind.walk,
      'HIKING': ActivityKind.walk,
      'WALKING_TREADMILL': ActivityKind.walk,
      'RUNNING': ActivityKind.run,
      'RUNNING_TREADMILL': ActivityKind.run,
      'BIKING': ActivityKind.cycle,
      'BIKING_STATIONARY': ActivityKind.cycle,
      'HAND_CYCLING': ActivityKind.cycle,
      'SWIMMING': ActivityKind.swim,
      'SWIMMING_POOL': ActivityKind.swim,
      'SWIMMING_OPEN_WATER': ActivityKind.swim,
      'TRADITIONAL_STRENGTH_TRAINING': ActivityKind.strength,
      'FUNCTIONAL_STRENGTH_TRAINING': ActivityKind.strength,
      'STRENGTH_TRAINING': ActivityKind.strength,
      'WEIGHTLIFTING': ActivityKind.strength,
      'YOGA': ActivityKind.yoga,
      'WHEELCHAIR_RUN_PACE': ActivityKind.other,
      'WHEELCHAIR_WALK_PACE': ActivityKind.other,
      'TENNIS': ActivityKind.other,
      'OTHER': ActivityKind.other,
    };
    expected.forEach((type, kind) {
      expect(activityKindForWorkoutType(type), kind, reason: type);
    });
    expect(activityKindForWorkoutType(null), ActivityKind.other);
    // Every plugin type maps to something without throwing.
    for (final t in HealthWorkoutActivityType.values) {
      activityKindForWorkoutType(t.name);
    }
  });

  test('keeps workouts that start in the window and have a length', () {
    final out = importedWorkouts(
      [
        workout('in', from, const Duration(minutes: 30)),
        workout('end', to, const Duration(minutes: 30)),
        workout(
          'before',
          from.subtract(const Duration(minutes: 1)),
          const Duration(minutes: 30),
        ),
        workout('empty', from.add(const Duration(hours: 1)), Duration.zero),
        workout(
          'steps',
          from.add(const Duration(hours: 2)),
          const Duration(hours: 1),
          kind: ActivitySampleKind.steps,
        ),
      ],
      from: from,
      to: to,
    );
    expect(out.map((w) => w.id), ['in']);
  });

  group('HealthWorkoutSource', () {
    late FakeHealthGateway gateway;
    late HealthWorkoutSource source;

    setUp(() {
      gateway = FakeHealthGateway(
        activity: [
          workout(
            'a',
            from.add(const Duration(hours: 1)),
            const Duration(minutes: 40),
            type: 'YOGA',
          ),
        ],
      );
      source = HealthWorkoutSource(gateway: gateway);
    });

    test('is named after the store', () {
      expect(source.name, 'Apple Health');
      gateway.platform = HealthPlatform.healthConnect;
      expect(source.name, 'Health Connect');
    });

    test('asks for workouts only', () async {
      expect(await source.requestAccess(), isTrue);
      expect(gateway.workoutAccessRequests, 1);
      expect(gateway.accessRequests, 0);
      gateway.grant = false;
      expect(await source.requestAccess(), isFalse);
    });

    test('reads workouts in the window', () async {
      final out = await source.workouts(from, to);
      expect(out.single.kind, ActivityKind.yoga);
      expect(await source.workouts(to, from), isEmpty);
    });

    test('denied access reads as no workouts; other errors throw', () async {
      gateway.failure = const SourceException(SourceErrorKind.permissionDenied);
      expect(await source.workouts(from, to), isEmpty);
      gateway.failure = const SourceException(SourceErrorKind.unavailable);
      expect(source.workouts(from, to), throwsA(isA<SourceException>()));
    });
  });
}
