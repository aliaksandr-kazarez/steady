import 'package:steady_core/steady_core.dart';

import 'health_gateway.dart';

/// Finished workouts from Apple Health or Health Connect, for the workout
/// import. Works whichever glucose source is active: it asks only for
/// workouts.
final class HealthWorkoutSource implements WorkoutSource {
  HealthWorkoutSource({required this.gateway});

  final HealthGateway gateway;

  @override
  String get name => gateway.platform.label;

  @override
  Future<bool> requestAccess() => gateway.requestWorkoutAccess();

  @override
  Future<List<ImportedWorkout>> workouts(DateTime from, DateTime to) async {
    if (!from.isBefore(to)) return const [];
    final List<HealthActivityRecord> records;
    try {
      records = await gateway.readActivity(
        ActivitySampleKind.workout,
        from,
        to,
      );
    } on SourceException catch (e) {
      // Health Connect says so when access is off; that is an empty store.
      if (e.kind == SourceErrorKind.permissionDenied) return const [];
      rethrow;
    }
    return importedWorkouts(records, from: from, to: to);
  }
}

/// Workout records that start in `from <= start < to`, as workouts with a
/// Steady activity kind. Records of other kinds or with no length are
/// dropped.
List<ImportedWorkout> importedWorkouts(
  Iterable<HealthActivityRecord> records, {
  required DateTime from,
  required DateTime to,
}) {
  final f = from.toUtc(), t = to.toUtc();
  return [
    for (final r in records)
      if (r.kind == ActivitySampleKind.workout &&
          !r.start.isBefore(f) &&
          r.start.isBefore(t) &&
          r.end.isAfter(r.start))
        ImportedWorkout(
          id: r.id,
          start: r.start,
          end: r.end,
          kind: activityKindForWorkoutType(r.workoutType),
          sourceId: r.sourceId,
        ),
  ];
}

/// The Steady activity kind for a health store workout type name (the
/// `health` plugin's `HealthWorkoutActivityType`, such as `RUNNING`).
/// Types Steady has no kind for are [ActivityKind.other].
ActivityKind activityKindForWorkoutType(String? type) {
  final t = type?.toUpperCase() ?? '';
  if (t.contains('WHEELCHAIR')) return ActivityKind.other;
  if (t.contains('YOGA')) return ActivityKind.yoga;
  if (t.contains('SWIM')) return ActivityKind.swim;
  if (t.contains('BIKING') || t.contains('CYCLING')) {
    return ActivityKind.cycle;
  }
  if (t.contains('RUNNING')) return ActivityKind.run;
  if (t.contains('WALKING') || t == 'HIKING') return ActivityKind.walk;
  if (t.contains('STRENGTH') || t.contains('WEIGHTLIFTING')) {
    return ActivityKind.strength;
  }
  return ActivityKind.other;
}
