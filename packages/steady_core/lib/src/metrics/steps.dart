import '../model/activity_sample.dart';
import '../model/time_range.dart';

/// The steps taken in [span], from step samples of any length. A sample
/// that only partly overlaps [span] counts in proportion to the overlap,
/// as if its steps were spread evenly over it. Other kinds are ignored.
double stepsIn(Iterable<ActivitySample> samples, TimeRange span) {
  var total = 0.0;
  for (final s in samples) {
    if (s.kind != ActivitySampleKind.steps) continue;
    final length = s.end.difference(s.start).inMilliseconds;
    if (length <= 0) {
      if (span.contains(s.start)) total += s.value;
      continue;
    }
    final from = s.start.isAfter(span.start) ? s.start : span.start;
    final to = s.end.isBefore(span.end) ? s.end : span.end;
    if (!to.isAfter(from)) continue;
    total += s.value * to.difference(from).inMilliseconds / length;
  }
  return total;
}
