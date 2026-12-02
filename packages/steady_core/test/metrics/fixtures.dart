import 'package:steady_core/steady_core.dart';

/// Local midnight of a plain winter day, so fixtures work in any zone.
final day0 = DateTime(2026, 1, 15);

/// [minutes] after [day0], in UTC like every time the metrics return.
DateTime at(num minutes) =>
    day0.add(Duration(seconds: (minutes * 60).round())).toUtc();

GlucoseReading r(num minute, double mgdl, {ReadingKind? kind}) =>
    GlucoseReading(
      time: at(minute),
      mgdl: mgdl,
      kind: kind ?? ReadingKind.history,
      source: SourceId.demo,
    );

/// Readings every [step] minutes from [from] (inclusive) to [to]
/// (exclusive), with values from [value].
List<GlucoseReading> every(
  int step,
  num from,
  num to,
  double Function(num minute) value,
) => [for (var m = from; m < to; m += step) r(m, value(m))];

TimeRange span(num from, num to) => TimeRange(at(from), at(to));
