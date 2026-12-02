import 'package:steady_core/steady_core.dart';

import 'llu_models.dart';

final _timestamp = RegExp(
  r'^(\d{1,2})/(\d{1,2})/(\d{4}) (\d{1,2}):(\d{2}):(\d{2}) ([AP]M)$',
);

/// Parses a LibreLinkUp `FactoryTimestamp`, such as `11/30/2026 5:41:00 PM`.
/// It is the sensor's time in UTC; the plain `Timestamp` field is the
/// phone's local time and is not used. Returns null when the text does not
/// match.
DateTime? parseFactoryTimestamp(String text) {
  final m = _timestamp.firstMatch(text.trim());
  if (m == null) return null;
  int g(int i) => int.parse(m.group(i)!);
  final month = g(1), day = g(2), year = g(3), minute = g(5), second = g(6);
  var hour = g(4);
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;
  if (hour < 1 || hour > 12 || minute > 59 || second > 59) return null;
  final pm = m.group(7) == 'PM';
  if (hour == 12) hour = 0;
  if (pm) hour += 12;
  final t = DateTime.utc(year, month, day, hour, minute, second);
  // Rejects dates such as 2/31 that DateTime would roll over.
  if (t.month != month || t.day != day) return null;
  return t;
}

/// LibreLinkUp's `TrendArrow`: 1 falling quickly to 5 rising quickly; 0
/// or anything else means no trend.
Trend? trendFromArrow(int? arrow) => switch (arrow) {
  1 => Trend.fallingFast,
  2 => Trend.falling,
  3 => Trend.flat,
  4 => Trend.rising,
  5 => Trend.risingFast,
  _ => null,
};

/// Turns a graph into readings with `from <= time < to`, oldest first and
/// unique per kind and time. Graph points are history; the current
/// measurement is the one live reading.
List<GlucoseReading> mapGraph(
  LluGraph graph, {
  required DateTime from,
  required DateTime to,
}) {
  final start = from.toUtc(), end = to.toUtc();
  final byKey = <(ReadingKind, int), GlucoseReading>{};
  void add(LluMeasurement m, ReadingKind kind, {bool withTrend = false}) {
    if (m.time.isBefore(start) || !m.time.isBefore(end)) return;
    if (!m.mgdl.isFinite || m.mgdl <= 0) return;
    byKey[(kind, m.time.millisecondsSinceEpoch)] = GlucoseReading(
      time: m.time,
      mgdl: m.mgdl,
      kind: kind,
      source: SourceId.libreLinkUp,
      trend: withTrend ? trendFromArrow(m.trendArrow) : null,
    );
  }

  for (final p in graph.points) {
    add(p, ReadingKind.history);
  }
  final current = graph.current;
  if (current != null) add(current, ReadingKind.live, withTrend: true);

  final readings = byKey.values.toList()
    ..sort((a, b) {
      final byTime = a.time.compareTo(b.time);
      return byTime != 0 ? byTime : a.kind.index.compareTo(b.kind.index);
    });
  return readings;
}

/// The live reading for a current measurement.
GlucoseReading liveReading(LluMeasurement m) => GlucoseReading(
  time: m.time,
  mgdl: m.mgdl,
  kind: ReadingKind.live,
  source: SourceId.libreLinkUp,
  trend: trendFromArrow(m.trendArrow),
);
