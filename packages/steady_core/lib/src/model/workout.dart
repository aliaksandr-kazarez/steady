import 'package:meta/meta.dart';

import 'log_entry.dart';

/// One finished workout as a health store holds it (Apple Health, Health
/// Connect), before it becomes an [ActivityEntry]. Times are UTC.
@immutable
final class ImportedWorkout {
  ImportedWorkout({
    required this.id,
    required DateTime start,
    required DateTime end,
    required this.kind,
    this.sourceId = '',
  }) : start = start.toUtc(),
       end = end.toUtc();

  /// The store's id of the workout. Stable across reads.
  final String id;
  final DateTime start;
  final DateTime end;
  final ActivityKind kind;

  /// Bundle id or package name of the app that recorded it.
  final String sourceId;

  Duration get duration => end.difference(start);

  @override
  bool operator ==(Object other) =>
      other is ImportedWorkout &&
      other.id == id &&
      other.start == start &&
      other.end == end &&
      other.kind == kind &&
      other.sourceId == sourceId;

  @override
  int get hashCode => Object.hash(id, start, end, kind, sourceId);

  @override
  String toString() =>
      'ImportedWorkout($id, ${start.toIso8601String()}, ${kind.name})';
}

/// Whether workouts are imported, and which ones were already handled.
@immutable
final class WorkoutImportState {
  WorkoutImportState({
    this.enabled = false,
    DateTime? lastRun,
    Map<String, DateTime> handled = const {},
  }) : lastRun = lastRun?.toUtc(),
       handled = Map.unmodifiable({
         for (final e in handled.entries) e.key: e.value.toUtc(),
       });

  /// The person turned the import on.
  final bool enabled;

  /// When the last import finished without error.
  final DateTime? lastRun;

  /// Store ids of workouts already added to the log or skipped as
  /// duplicates, to the workout's start. A handled workout is never added
  /// again, so an imported entry the person deleted stays deleted.
  final Map<String, DateTime> handled;

  WorkoutImportState copyWith({
    bool? enabled,
    DateTime? lastRun,
    Map<String, DateTime>? handled,
  }) => WorkoutImportState(
    enabled: enabled ?? this.enabled,
    lastRun: lastRun ?? this.lastRun,
    handled: handled ?? this.handled,
  );

  @override
  bool operator ==(Object other) {
    if (other is! WorkoutImportState ||
        other.enabled != enabled ||
        other.lastRun != lastRun ||
        other.handled.length != handled.length) {
      return false;
    }
    for (final e in handled.entries) {
      if (other.handled[e.key] != e.value) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    enabled,
    lastRun,
    Object.hashAllUnordered([
      for (final e in handled.entries) Object.hash(e.key, e.value),
    ]),
  );
}
