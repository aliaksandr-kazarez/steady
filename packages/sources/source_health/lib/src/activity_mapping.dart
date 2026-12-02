import 'package:steady_core/steady_core.dart';

import 'health_gateway.dart';

/// Maps health-store records of one [kind] to samples that start in
/// `from <= start < to`, oldest first, one per start.
///
/// * Steps: the gateway already returns totals per interval, merged across
///   writers by the store; empty intervals are dropped.
/// * Workouts: the value is active minutes. Two workouts with the same
///   start (a watch and a phone app) keep the longer one.
/// * Sleep: asleep stages from every writer are merged into continuous
///   blocks, so a watch and a sleep app do not double-count a night. The
///   value is minutes asleep in the block.
List<ActivitySample> mapActivityRecords(
  ActivitySampleKind kind,
  Iterable<HealthActivityRecord> records, {
  required DateTime from,
  required DateTime to,
}) {
  final fromUtc = from.toUtc();
  final toUtc = to.toUtc();
  final inWindow = [
    for (final r in records)
      if (r.kind == kind &&
          !r.start.isBefore(fromUtc) &&
          r.start.isBefore(toUtc) &&
          !r.end.isBefore(r.start))
        r,
  ]..sort((a, b) => a.start.compareTo(b.start));

  return switch (kind) {
    ActivitySampleKind.steps => _steps(inWindow),
    ActivitySampleKind.workout => _workouts(inWindow),
    ActivitySampleKind.sleep => _sleep(inWindow),
  };
}

List<ActivitySample> _steps(List<HealthActivityRecord> records) {
  final byStart = <DateTime, HealthActivityRecord>{};
  for (final r in records) {
    if (!(r.value > 0) || !r.value.isFinite) continue;
    final existing = byStart[r.start];
    if (existing == null || r.value > existing.value) byStart[r.start] = r;
  }
  return [
    for (final r in byStart.values)
      ActivitySample(
        start: r.start,
        end: r.end,
        kind: ActivitySampleKind.steps,
        value: r.value.roundToDouble(),
      ),
  ];
}

List<ActivitySample> _workouts(List<HealthActivityRecord> records) {
  final byStart = <DateTime, HealthActivityRecord>{};
  for (final r in records) {
    if (r.end == r.start) continue;
    final existing = byStart[r.start];
    if (existing == null || r.end.isAfter(existing.end)) byStart[r.start] = r;
  }
  return [
    for (final r in byStart.values)
      ActivitySample(
        start: r.start,
        end: r.end,
        kind: ActivitySampleKind.workout,
        value: _minutes(r.start, r.end),
      ),
  ];
}

List<ActivitySample> _sleep(List<HealthActivityRecord> records) {
  final out = <ActivitySample>[];
  DateTime? blockStart;
  DateTime? blockEnd;
  var asleepMs = 0;
  DateTime? coveredTo;

  void close() {
    if (blockStart == null) return;
    out.add(
      ActivitySample(
        start: blockStart!,
        end: blockEnd!,
        kind: ActivitySampleKind.sleep,
        value: (asleepMs / 60000 * 10).roundToDouble() / 10,
      ),
    );
    blockStart = null;
  }

  for (final r in records) {
    if (r.end == r.start) continue;
    if (blockStart == null || r.start.isAfter(blockEnd!)) {
      close();
      blockStart = r.start;
      blockEnd = r.end;
      coveredTo = r.start;
      asleepMs = 0;
    }
    // Count only the part not yet covered by an earlier, overlapping stage.
    final countFrom = r.start.isAfter(coveredTo!) ? r.start : coveredTo;
    if (r.end.isAfter(countFrom)) {
      asleepMs += r.end.difference(countFrom).inMilliseconds;
      coveredTo = r.end;
    }
    if (r.end.isAfter(blockEnd)) blockEnd = r.end;
  }
  close();
  return out;
}

double _minutes(DateTime start, DateTime end) =>
    (end.difference(start).inMilliseconds / 60000 * 10).roundToDouble() / 10;
