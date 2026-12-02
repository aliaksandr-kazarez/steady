import 'package:meta/meta.dart';

enum ActivitySampleKind {
  /// [ActivitySample.value] is the number of steps in the interval.
  steps,

  /// [ActivitySample.value] is active minutes.
  workout,

  /// [ActivitySample.value] is minutes asleep.
  sleep,
}

/// A measured interval of activity or sleep from Apple Health or Health
/// Connect. Times are UTC. A stored sample is identified by ([kind],
/// [start]).
@immutable
final class ActivitySample {
  ActivitySample({
    required DateTime start,
    required DateTime end,
    required this.kind,
    required this.value,
  }) : start = start.toUtc(),
       end = end.toUtc();

  final DateTime start;
  final DateTime end;
  final ActivitySampleKind kind;
  final double value;

  Duration get duration => end.difference(start);

  @override
  bool operator ==(Object other) =>
      other is ActivitySample &&
      other.start == start &&
      other.end == end &&
      other.kind == kind &&
      other.value == value;

  @override
  int get hashCode => Object.hash(start, end, kind, value);

  @override
  String toString() =>
      'ActivitySample(${kind.name}, ${start.toIso8601String()}, $value)';
}
