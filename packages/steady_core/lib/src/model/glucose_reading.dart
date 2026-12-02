import 'package:meta/meta.dart';

import 'source_id.dart';
import 'trend.dart';

/// Where a reading sits in the sensor's data model.
enum ReadingKind {
  /// The sensor's regular record, usually one every 5 minutes.
  history,

  /// A current, minute-by-minute value.
  live,
}

/// One glucose measurement. The value is always mg/dL and the time is
/// always UTC (a local [DateTime] is converted on construction).
///
/// A stored reading is identified by ([source], [kind], [time]).
@immutable
final class GlucoseReading {
  GlucoseReading({
    required DateTime time,
    required this.mgdl,
    required this.source,
    this.kind = ReadingKind.history,
    this.trend,
  }) : time = time.toUtc();

  final DateTime time;
  final double mgdl;
  final ReadingKind kind;
  final SourceId source;

  /// The trend the source reported, if it reports one.
  final Trend? trend;

  GlucoseReading copyWith({
    DateTime? time,
    double? mgdl,
    ReadingKind? kind,
    SourceId? source,
    Trend? Function()? trend,
  }) => GlucoseReading(
    time: time ?? this.time,
    mgdl: mgdl ?? this.mgdl,
    kind: kind ?? this.kind,
    source: source ?? this.source,
    trend: trend != null ? trend() : this.trend,
  );

  @override
  bool operator ==(Object other) =>
      other is GlucoseReading &&
      other.time == time &&
      other.mgdl == mgdl &&
      other.kind == kind &&
      other.source == source &&
      other.trend == trend;

  @override
  int get hashCode => Object.hash(time, mgdl, kind, source, trend);

  @override
  String toString() =>
      'GlucoseReading(${time.toIso8601String()}, $mgdl, ${kind.name}, $source)';
}
