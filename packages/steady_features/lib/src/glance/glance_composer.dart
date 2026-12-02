import 'dart:math' as math;

import 'package:steady_core/steady_core.dart';

import '../today/today_copy.dart';

/// Builds the [GlanceSnapshot] that the Home Screen and Lock Screen
/// widgets draw. Every word and number is made here, so the native widget
/// code only lays it out.
///
/// The words follow the Home screen: the same value, trend, band and
/// "4 min ago" line, and the same point at which a reading counts as stale.
final class GlanceComposer {
  const GlanceComposer({this.staleAfter = const Duration(minutes: 15)});

  /// Matches [TodayCubit.staleAfter].
  final Duration staleAfter;

  static const shortSpan = Duration(hours: 3);
  static const longSpan = Duration(hours: 12);

  /// Room above and below the curve and the target range, in mg/dL.
  static const chartPadding = 10.0;

  /// Placeholder value while there is no reading.
  static const noValue = '--';
  static const noReadingText = 'No readings yet';

  /// Reads the last [longSpan] from [readings] and composes.
  Future<GlanceSnapshot> load(
    GlucoseRepository readings,
    AppSettings settings,
    DateTime now,
  ) async {
    final series = await readings.range(
      now.subtract(longSpan),
      now.add(const Duration(minutes: 1)),
    );
    return compose(series, settings, now);
  }

  /// [series] holds at least the last [longSpan] before [now].
  GlanceSnapshot compose(
    GlucoseSeries series,
    AppSettings settings,
    DateTime now,
  ) {
    final unit = settings.unit;
    final range = settings.targetRange;
    final latest = series.latest;
    if (latest == null) {
      return GlanceSnapshot(
        generatedAt: now,
        valueText: noValue,
        unitLabel: unit.label,
        trendLabel: TodayCopy.trend(null),
        isStale: true,
        targetLow: range.low,
        targetHigh: range.high,
        chartLow: range.low - chartPadding * 4,
        chartHigh: range.high + chartPadding * 4,
        moments: [GlanceMoment(now, noReadingText, isStale: true)],
      );
    }

    final stale = now.difference(latest.time) > staleAfter;
    final trend = stale ? null : series.currentTrend();
    final band = range.classify(latest.mgdl);
    final short = _curve(series, now.subtract(shortSpan), now, 5);
    final long = _curve(series, now.subtract(longSpan), now, 15);
    var lo = math.min(range.low, latest.mgdl);
    var hi = math.max(range.high, latest.mgdl);
    for (final p in long) {
      lo = math.min(lo, p.mgdl);
      hi = math.max(hi, p.mgdl);
    }
    return GlanceSnapshot(
      generatedAt: now,
      readingTime: latest.time,
      mgdl: latest.mgdl,
      valueText: unit.format(latest.mgdl),
      unitLabel: unit.label,
      trend: trend,
      trendLabel: TodayCopy.trend(trend),
      band: band,
      bandLabel: stale ? '' : TodayCopy.band(band),
      isStale: stale,
      targetLow: range.low,
      targetHigh: range.high,
      last3Hours: short,
      last12Hours: long,
      chartLow: math.max(0, lo - chartPadding),
      chartHigh: hi + chartPadding,
      moments: moments(latest.time, now),
    );
  }

  /// The age line from [now] on: one moment each time its words or the
  /// stale flag change. After an hour the words stop changing ("No reading
  /// since 14:05"), so the list is short.
  List<GlanceMoment> moments(DateTime readingTime, DateTime now) {
    final times = <DateTime>[
      now,
      for (var k = 1; k <= 60; k++) readingTime.add(Duration(minutes: k)),
      readingTime.add(staleAfter + const Duration(seconds: 1)),
    ]..sort();
    final out = <GlanceMoment>[];
    for (final t in times) {
      if (t.isBefore(now)) continue;
      final stale = t.difference(readingTime) > staleAfter;
      final text = TodayCopy.readingAge(readingTime, t, stale);
      if (out.isNotEmpty &&
          out.last.ageText == text &&
          out.last.isStale == stale) {
        continue;
      }
      out.add(GlanceMoment(t, text, isStale: stale));
    }
    return out;
  }

  /// The readings from [from] to [to], keeping the lowest and highest of
  /// every [minutes] bucket so short peaks still show at widget size.
  static List<GlancePoint> _curve(
    GlucoseSeries series,
    DateTime from,
    DateTime to,
    int minutes,
  ) => [
    for (final r
        in series
            .window(from, to.add(const Duration(milliseconds: 1)))
            .resample(Duration(minutes: minutes))
            .readings)
      GlancePoint(r.time, r.mgdl),
  ];
}
