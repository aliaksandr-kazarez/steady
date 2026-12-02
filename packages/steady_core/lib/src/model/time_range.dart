import 'package:meta/meta.dart';

/// A half-open span of time: [start] is included, [end] is not. UTC.
@immutable
final class TimeRange {
  TimeRange(DateTime start, DateTime end)
    : start = start.toUtc(),
      end = end.toUtc() {
    if (this.end.isBefore(this.start)) {
      throw ArgumentError('TimeRange end $end is before start $start');
    }
  }

  /// The smallest range that includes every instant in [times], which must
  /// not be empty.
  factory TimeRange.covering(Iterable<DateTime> times) {
    final it = times.iterator;
    if (!it.moveNext()) throw ArgumentError('times is empty');
    var min = it.current, max = it.current;
    while (it.moveNext()) {
      if (it.current.isBefore(min)) min = it.current;
      if (it.current.isAfter(max)) max = it.current;
    }
    return TimeRange(min, max.add(const Duration(milliseconds: 1)));
  }

  final DateTime start;
  final DateTime end;

  Duration get duration => end.difference(start);
  bool get isEmpty => !end.isAfter(start);

  bool contains(DateTime t) => !t.isBefore(start) && t.isBefore(end);

  bool overlaps(TimeRange other) =>
      start.isBefore(other.end) && other.start.isBefore(end);

  /// The smallest range that includes both this and [other].
  TimeRange union(TimeRange other) => TimeRange(
    start.isBefore(other.start) ? start : other.start,
    end.isAfter(other.end) ? end : other.end,
  );

  @override
  bool operator ==(Object other) =>
      other is TimeRange && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);

  @override
  String toString() =>
      'TimeRange(${start.toIso8601String()}, ${end.toIso8601String()})';
}
