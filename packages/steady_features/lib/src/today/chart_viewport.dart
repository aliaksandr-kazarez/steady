import 'package:meta/meta.dart';
import 'package:steady_core/steady_core.dart';

/// The part of the stored readings the Home chart shows: how much time
/// ([span]) and where its right edge is.
///
/// While [end] is null the chart is live: its right edge is now and moves
/// with the clock. Dragging the chart back pins the edge to a time; coming
/// back to now makes it live again. The edge never passes now, and never
/// goes further back than the oldest reading allows.
@immutable
final class ChartViewport {
  const ChartViewport({required this.span, this.end});

  final Duration span;

  /// The right edge, or null while it follows now.
  final DateTime? end;

  bool get isLive => end == null;

  /// The shown window at [now].
  TimeRange window(DateTime now) {
    final e = end ?? now;
    return TimeRange(e.subtract(span), e);
  }

  /// The moment the rest of the screen is about: now while live, otherwise
  /// the middle of the window. Its local day is the day in view.
  DateTime focus(DateTime now) {
    final e = end;
    return e == null ? now : e.subtract(_scaled(span, 0.5));
  }

  /// The oldest allowed right edge: the oldest reading sits a quarter of
  /// the way in, so the empty space says "this is the start". Null when
  /// there is nothing earlier than the live window to show.
  DateTime? oldestEnd(DateTime now, DateTime? earliest) {
    if (earliest == null) return null;
    final oldest = earliest.add(_scaled(span, 0.75));
    return oldest.isBefore(now) ? oldest : null;
  }

  /// Whether there is anything further back to show.
  bool canGoBack(DateTime now, DateTime? earliest) {
    final oldest = oldestEnd(now, earliest);
    return oldest != null && (end ?? now).isAfter(oldest);
  }

  /// Moved by [delta]; a positive delta goes back in time.
  ChartViewport pannedBy(
    Duration delta, {
    required DateTime now,
    required DateTime? earliest,
  }) => _at((end ?? now).subtract(delta), now, earliest);

  /// The whole local [day], midnight to midnight: at least 24 hours wide,
  /// ending where the day ends. Today, or anything later, is live.
  ChartViewport showingDay(
    TimeRange day, {
    required DateTime now,
    required DateTime? earliest,
  }) {
    const whole = Duration(hours: 24);
    final wide = ChartViewport(span: span < whole ? whole : span);
    if (!day.end.isBefore(now)) return wide;
    return wide._at(day.end, now, earliest);
  }

  /// The same place at another zoom. A live chart stays live; otherwise
  /// the middle of the window stays where it is.
  ChartViewport withSpan(
    Duration span, {
    required DateTime now,
    required DateTime? earliest,
  }) {
    final e = end;
    if (e == null) return ChartViewport(span: span);
    final middle = e.subtract(_scaled(this.span, 0.5));
    return ChartViewport(span: span)
        ._at(middle.add(_scaled(span, 0.5)), now, earliest);
  }

  /// Back to now.
  ChartViewport toLive() => ChartViewport(span: span);

  ChartViewport _at(DateTime target, DateTime now, DateTime? earliest) {
    final oldest = oldestEnd(now, earliest);
    if (oldest == null) return ChartViewport(span: span);
    var e = target.isBefore(oldest) ? oldest : target;
    // Within half a percent of now counts as now, so a drag or a fling
    // that ends at the edge goes live instead of sitting a pixel short.
    final snap = _scaled(span, 0.005);
    if (!e.isBefore(now.subtract(snap))) return ChartViewport(span: span);
    e = e.toUtc();
    return ChartViewport(span: span, end: e);
  }

  static Duration _scaled(Duration d, double f) =>
      Duration(microseconds: (d.inMicroseconds * f).round());

  @override
  bool operator ==(Object other) =>
      other is ChartViewport && other.span == span && other.end == end;

  @override
  int get hashCode => Object.hash(span, end);

  @override
  String toString() =>
      'ChartViewport(${span.inHours} h, ${end?.toIso8601String() ?? 'live'})';
}
