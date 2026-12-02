import 'package:meta/meta.dart';

import '../model/activity_sample.dart';
import '../model/target_range.dart';
import '../model/time_range.dart';
import '../series/glucose_series.dart';
import 'glucose_stats.dart';

/// Sleep samples as blocks: only [ActivitySampleKind.sleep], oldest first,
/// with blocks that overlap or touch merged into one. Two sources that
/// recorded the same night (a watch and a phone app, or an import that
/// ran twice while the night was still being written) count once; the
/// merged block keeps the larger time asleep.
List<ActivitySample> sleepBlocks(Iterable<ActivitySample> samples) {
  final sorted = [
    for (final s in samples)
      if (s.kind == ActivitySampleKind.sleep && s.end.isAfter(s.start)) s,
  ]..sort((a, b) => a.start.compareTo(b.start));
  final out = <ActivitySample>[];
  for (final s in sorted) {
    if (out.isNotEmpty && !s.start.isAfter(out.last.end)) {
      final last = out.removeLast();
      final end = s.end.isAfter(last.end) ? s.end : last.end;
      final asleep = s.value > last.value ? s.value : last.value;
      final span = end.difference(last.start).inMilliseconds / 60000;
      out.add(
        ActivitySample(
          start: last.start,
          end: end,
          kind: ActivitySampleKind.sleep,
          value: asleep > span ? span : asleep,
        ),
      );
    } else {
      out.add(s);
    }
  }
  return out;
}

/// The longest awake gap that still counts as the same night. Apple Health
/// and Health Connect write a night as many short stages with the awake
/// minutes left out; a gap longer than this starts a new sleep (a nap, or
/// the next night).
const sleepSessionMaxGap = Duration(minutes: 90);

/// One night (or nap) of sleep: the [sleepBlocks] that follow each other
/// with awake gaps of at most [sleepSessionMaxGap].
@immutable
final class SleepSession {
  SleepSession(List<ActivitySample> blocks)
    : assert(blocks.isNotEmpty, 'a session has at least one block'),
      blocks = List.unmodifiable(blocks);

  /// The blocks asleep, oldest first.
  final List<ActivitySample> blocks;

  DateTime get start => blocks.first.start;
  DateTime get end => blocks.last.end;

  /// Time asleep, as the health store counts it: the blocks' minutes
  /// asleep, the awake gaps left out.
  Duration get asleep => Duration(
    minutes: blocks.fold<double>(0, (sum, b) => sum + b.value).round(),
  );

  /// How many times the sleep was interrupted: the awake gaps between
  /// blocks.
  int get interruptions => blocks.length - 1;

  /// The awake time between blocks.
  Duration get awake {
    var out = Duration.zero;
    for (var i = 1; i < blocks.length; i++) {
      out += blocks[i].start.difference(blocks[i - 1].end);
    }
    return out;
  }

  /// The id a screen gives this session: stable while the night is still
  /// being written, since the first block's start does not change.
  String get id => 'sleep-${start.millisecondsSinceEpoch}';

  @override
  bool operator ==(Object other) {
    if (other is! SleepSession || other.blocks.length != blocks.length) {
      return false;
    }
    for (var i = 0; i < blocks.length; i++) {
      if (other.blocks[i] != blocks[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll(blocks);

  @override
  String toString() =>
      'SleepSession(${start.toIso8601String()} – ${end.toIso8601String()}, '
      '${blocks.length} blocks)';
}

/// [sleepBlocks] of [samples] grouped into nights: blocks whose awake gap
/// is at most [maxGap] join one [SleepSession]. Oldest first.
List<SleepSession> sleepSessions(
  Iterable<ActivitySample> samples, {
  Duration maxGap = sleepSessionMaxGap,
}) {
  final out = <SleepSession>[];
  var current = <ActivitySample>[];
  for (final b in sleepBlocks(samples)) {
    if (current.isNotEmpty && b.start.difference(current.last.end) > maxGap) {
      out.add(SleepSession(current));
      current = <ActivitySample>[];
    }
    current.add(b);
  }
  if (current.isNotEmpty) out.add(SleepSession(current));
  return out;
}

/// Glucose while asleep, over one or more sleep blocks: how long, how
/// much of it in range, the average, the lowest and the highest.
@immutable
final class SleepGlucose {
  const SleepGlucose({
    required this.sessions,
    required this.blocks,
    required this.asleep,
    required this.covered,
    required this.inRange,
    required this.meanMgdl,
    required this.minMgdl,
    required this.maxMgdl,
  });

  /// The [sleepSessions] of [samples] that start before [until], with the
  /// readings in their blocks (the awake gaps left out).
  factory SleepGlucose.of(
    GlucoseSeries series,
    Iterable<ActivitySample> samples, {
    TargetRange range = TargetRange.standard,
    DateTime? until,
  }) {
    final sessions = [
      for (final n in sleepSessions(samples))
        if (until == null || n.start.isBefore(until))
          SleepSession([
            for (final b in n.blocks)
              if (until == null || b.start.isBefore(until)) b,
          ]),
    ];
    final blocks = [for (final n in sessions) ...n.blocks];
    var asleepMin = 0.0;
    var covered = Duration.zero, inRange = Duration.zero;
    var sum = 0.0;
    double? lo, hi;
    for (final b in blocks) {
      asleepMin += b.value;
      final end = until != null && b.end.isAfter(until) ? until : b.end;
      final s = GlucoseStats.of(series, TimeRange(b.start, end), range: range);
      final mean = s.meanMgdl;
      if (mean == null) continue;
      covered += s.covered;
      inRange += s.timeInBands[GlucoseBand.inRange]!;
      sum += mean * s.covered.inMilliseconds;
      if (lo == null || s.minMgdl! < lo) lo = s.minMgdl;
      if (hi == null || s.maxMgdl! > hi) hi = s.maxMgdl;
    }
    return SleepGlucose(
      sessions: sessions,
      blocks: blocks,
      asleep: Duration(minutes: asleepMin.round()),
      covered: covered,
      inRange: covered == Duration.zero
          ? null
          : inRange.inMilliseconds / covered.inMilliseconds,
      meanMgdl: covered == Duration.zero ? null : sum / covered.inMilliseconds,
      minMgdl: lo,
      maxMgdl: hi,
    );
  }

  /// The nights (or naps), oldest first.
  final List<SleepSession> sessions;

  /// The blocks asleep of every session, oldest first.
  final List<ActivitySample> blocks;

  /// Time asleep, as the health store counts it (awake time in bed left
  /// out).
  final Duration asleep;

  /// How much of the blocks has sensor readings.
  final Duration covered;

  /// Share of [covered] in the target range; null without readings.
  final double? inRange;
  final double? meanMgdl;
  final double? minMgdl;
  final double? maxMgdl;

  bool get hasGlucose => meanMgdl != null;
}
