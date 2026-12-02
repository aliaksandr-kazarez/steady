import 'package:steady_core/steady_core.dart';

/// Monday 30 November 2026, 09:41 local: the moment most tests run at.
final now = DateTime(2026, 11, 30, 9, 41);

/// One reading every [step] from [from] to [to] (exclusive), local times,
/// with [value] giving the mg/dL for each time.
List<GlucoseReading> readings(
  DateTime from,
  DateTime to, {
  double Function(DateTime t)? value,
  Duration step = const Duration(minutes: 5),
}) => [
  for (var t = from; t.isBefore(to); t = t.add(step))
    GlucoseReading(
      time: t,
      mgdl: value == null ? 100 : value(t),
      source: SourceId.demo,
    ),
];

/// [days] days of readings up to [until] (defaults to [now]).
GlucoseSeries days(
  int days, {
  double Function(DateTime t)? value,
  DateTime? until,
}) {
  final end = until ?? now;
  return GlucoseSeries(
    readings(end.subtract(Duration(days: days)), end, value: value),
  );
}
