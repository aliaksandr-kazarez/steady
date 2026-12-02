import 'dart:async';

import 'package:meta/meta.dart';

import '../clock.dart';
import '../model/log_entry.dart';
import '../model/workout.dart';
import '../ports/repositories.dart';
import '../ports/workout_source.dart';

/// The log entry id an imported workout gets. Stable, so the same
/// workout always maps to the same entry.
String workoutEntryId(ImportedWorkout w) => 'workout-${w.id}';

/// What [planWorkoutImport] decided.
@immutable
final class WorkoutImportPlan {
  const WorkoutImportPlan({required this.add, required this.handled});

  /// New activity entries, oldest first.
  final List<ActivityEntry> add;

  /// Every workout looked at that must not be looked at again (added or
  /// skipped as a duplicate), id to start.
  final Map<String, DateTime> handled;
}

/// Decides which [workouts] become activity entries.
///
/// * A workout already in [handled] is left alone, so an imported entry
///   the person deleted or edited stays that way.
/// * Workouts shorter than [minDuration] are dropped, and not remembered,
///   because the store may still be extending them.
/// * Two workouts that are the same session (a watch and a phone app both
///   recorded it) count once: the longer one is kept.
/// * A workout that is the same session as an activity already in the log
///   ([existing], logged by hand or imported earlier) is skipped.
///
/// Two sessions are the same when they start within [sameStart] of each
/// other or overlap by at least half of the shorter one.
WorkoutImportPlan planWorkoutImport({
  required Iterable<ImportedWorkout> workouts,
  required Iterable<LogEntry> existing,
  required Map<String, DateTime> handled,
  Duration Function(DateTime time)? utcOffsetAt,
  Duration minDuration = const Duration(minutes: 5),
  Duration sameStart = const Duration(minutes: 10),
}) {
  final offsetAt = utcOffsetAt ?? _localOffset;
  final logged = [
    for (final e in existing)
      if (e is ActivityEntry) (e.time, e.end),
  ];
  final candidates =
      [
        for (final w in workouts)
          if (!handled.containsKey(w.id) &&
              w.end.isAfter(w.start) &&
              w.duration >= minDuration)
            w,
      ]..sort((a, b) {
        // Longer first among equal starts, so it wins the duplicate check.
        final byStart = a.start.compareTo(b.start);
        return byStart != 0 ? byStart : b.duration.compareTo(a.duration);
      });

  final seen = <String, DateTime>{};
  final kept = <ImportedWorkout>[];
  for (final w in candidates) {
    if (seen.containsKey(w.id)) continue;
    seen[w.id] = w.start;
    if (logged.any((l) => _same(w.start, w.end, l.$1, l.$2, sameStart))) {
      continue;
    }
    final twin = kept.indexWhere(
      (k) => _same(w.start, w.end, k.start, k.end, sameStart),
    );
    if (twin < 0) {
      kept.add(w);
    } else if (w.duration > kept[twin].duration) {
      kept[twin] = w;
    }
  }
  kept.sort((a, b) => a.start.compareTo(b.start));
  return WorkoutImportPlan(
    add: [
      for (final w in kept)
        ActivityEntry(
          id: workoutEntryId(w),
          time: w.start,
          utcOffset: offsetAt(w.start),
          kind: w.kind,
          duration: w.duration,
          origin: EntryOrigin.health,
        ),
    ],
    handled: seen,
  );
}

Duration _localOffset(DateTime t) => t.toLocal().timeZoneOffset;

bool _same(
  DateTime aStart,
  DateTime aEnd,
  DateTime bStart,
  DateTime bEnd,
  Duration sameStart,
) {
  if (aStart.difference(bStart).abs() <= sameStart) return true;
  final from = aStart.isAfter(bStart) ? aStart : bStart;
  final to = aEnd.isBefore(bEnd) ? aEnd : bEnd;
  if (!to.isAfter(from)) return false;
  final shorter = aEnd.difference(aStart) < bEnd.difference(bStart)
      ? aEnd.difference(aStart)
      : bEnd.difference(bStart);
  return to.difference(from) * 2 >= shorter;
}

/// What one [WorkoutImporter.run] did.
@immutable
final class WorkoutImportResult {
  const WorkoutImportResult({this.added = 0, this.skipped = false, this.error});

  /// Entries added to the log.
  final int added;

  /// True when the import is off and nothing was asked of the source.
  final bool skipped;

  /// Set when the source failed.
  final Object? error;

  bool get ok => error == null;
}

/// Adds finished workouts from a [WorkoutSource] to the [LogRepository] as
/// activity entries, so they show on the chart like activity logged by
/// hand.
///
/// Each [run] reads from the last successful run minus [overlap] (stores
/// often receive a watch's workouts late), or [firstLookback] on the first
/// run, up to now. Handled ids older than [forgetAfter] are dropped, since
/// a read never reaches that far back again.
final class WorkoutImporter {
  WorkoutImporter({
    required this.source,
    required this.logs,
    required this.store,
    required this.clock,
    this.utcOffsetAt,
    this.firstLookback = const Duration(days: 14),
    this.overlap = const Duration(days: 2),
    this.forgetAfter = const Duration(days: 30),
  });

  final WorkoutSource source;
  final LogRepository logs;
  final WorkoutImportStore store;
  final Clock clock;

  /// The device's UTC offset at a time; defaults to the local zone.
  final Duration Function(DateTime time)? utcOffsetAt;
  final Duration firstLookback;
  final Duration overlap;
  final Duration forgetAfter;

  Future<WorkoutImportResult>? _running;

  /// Asks for access and, when given, turns the import on and runs it.
  /// Returns that run's result, or null when access was declined.
  Future<WorkoutImportResult?> enable() async {
    final granted = await source.requestAccess();
    if (!granted) return null;
    final s = await store.read();
    await store.write(s.copyWith(enabled: true));
    return run();
  }

  /// Turns the import off. Entries imported so far stay in the log.
  Future<void> disable() async {
    final s = await store.read();
    await store.write(s.copyWith(enabled: false));
  }

  /// Imports new workouts when the import is on. Runs one at a time; a
  /// call while one runs gets that run's result.
  Future<WorkoutImportResult> run() {
    return _running ??= _run().whenComplete(() => _running = null);
  }

  Future<WorkoutImportResult> _run() async {
    final state = await store.read();
    if (!state.enabled) return const WorkoutImportResult(skipped: true);
    final now = clock().toUtc();
    final earliest = now.subtract(firstLookback);
    final last = state.lastRun;
    var from = last == null ? earliest : last.subtract(overlap);
    if (from.isBefore(earliest)) from = earliest;

    final List<ImportedWorkout> workouts;
    try {
      workouts = await source.workouts(from, now);
    } on Object catch (e) {
      return WorkoutImportResult(error: e);
    }
    // Entries that could be the same session as a workout in the window.
    final existing = await logs.range(
      from.subtract(const Duration(days: 1)),
      now.add(const Duration(days: 1)),
    );
    final plan = planWorkoutImport(
      workouts: workouts,
      existing: existing,
      handled: state.handled,
      utcOffsetAt: utcOffsetAt,
    );
    for (final e in plan.add) {
      await logs.save(e);
    }
    final keepAfter = now.subtract(forgetAfter);
    // The person may have switched the import off meanwhile.
    final latest = await store.read();
    await store.write(
      latest.copyWith(
        lastRun: now,
        handled: {
          for (final e in {...latest.handled, ...plan.handled}.entries)
            if (!e.value.isBefore(keepAfter)) e.key: e.value,
        },
      ),
    );
    return WorkoutImportResult(added: plan.add.length);
  }
}
