import 'dart:async';

import '../clock.dart';
import '../model/activity_sample.dart';
import '../ports/repositories.dart';
import '../ports/sleep_source.dart';
import '../ports/steps_source.dart';
import 'workout_import.dart';

/// Copies samples from a health store into the [ActivityRepository], where
/// Home and Insights read them, while its switch in Settings is on.
/// [SleepImporter] and [StepsImporter] are the two there are.
///
/// Each [run] reads from the last successful run minus [overlap] (data is
/// often written to the store late, or in batches), or [firstLookback] on
/// the first run, up to now. The switch and the last run are kept in a
/// [WorkoutImportStore] of its own; its handled ids are not used, since
/// stored samples are replaced by (kind, start).
abstract base class SampleImporter {
  SampleImporter({
    required this.activity,
    required this.store,
    required this.clock,
    this.firstLookback = const Duration(days: 14),
    this.overlap = const Duration(days: 2),
  });

  final ActivityRepository activity;
  final WorkoutImportStore store;
  final Clock clock;
  final Duration firstLookback;
  final Duration overlap;

  Future<WorkoutImportResult>? _running;

  /// Shows the store's access sheet for this kind of data.
  Future<bool> requestAccess();

  /// Reads the samples for `from <= start < to`.
  Future<List<ActivitySample>> read(DateTime from, DateTime to);

  /// Where a read that would start at [from] starts instead.
  DateTime alignStart(DateTime from) => from;

  /// Asks for access and, when given, turns the import on and runs it.
  /// Returns that run's result, or null when access was declined.
  Future<WorkoutImportResult?> enable() async {
    final granted = await requestAccess();
    if (!granted) return null;
    final s = await store.read();
    await store.write(s.copyWith(enabled: true));
    return run();
  }

  /// Turns the import off. What was read so far stays.
  Future<void> disable() async {
    final s = await store.read();
    await store.write(s.copyWith(enabled: false));
  }

  /// Reads new samples when the import is on. One run at a time.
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
    from = alignStart(from);
    try {
      final samples = await read(from, now);
      await activity.upsert(samples);
      final latest = await store.read();
      await store.write(latest.copyWith(lastRun: now));
      return WorkoutImportResult(added: samples.length);
    } on Object catch (e) {
      return WorkoutImportResult(error: e);
    }
  }
}

/// Copies time asleep from a [SleepSource] into the [ActivityRepository].
final class SleepImporter extends SampleImporter {
  SleepImporter({
    required this.source,
    required super.activity,
    required super.store,
    required super.clock,
    super.firstLookback,
    super.overlap,
  });

  final SleepSource source;

  @override
  Future<bool> requestAccess() => source.requestAccess();

  @override
  Future<List<ActivitySample>> read(DateTime from, DateTime to) =>
      source.sleep(from, to);
}

/// Copies hourly step totals from a [StepsSource] into the
/// [ActivityRepository].
///
/// Reads start on a whole UTC hour, so every run asks the store for the
/// same hours and an hour read again (the one still running last time)
/// replaces its stored total instead of adding a second one.
final class StepsImporter extends SampleImporter {
  StepsImporter({
    required this.source,
    required super.activity,
    required super.store,
    required super.clock,
    super.firstLookback,
    super.overlap,
  });

  final StepsSource source;

  @override
  Future<bool> requestAccess() => source.requestAccess();

  @override
  Future<List<ActivitySample>> read(DateTime from, DateTime to) =>
      source.steps(from, to);

  @override
  DateTime alignStart(DateTime from) {
    final u = from.toUtc();
    return DateTime.utc(u.year, u.month, u.day, u.hour);
  }
}
