import '../learn/read_triggers.dart';

import 'package:meta/meta.dart';
import 'package:steady_core/steady_core.dart';

import '../copy/formats.dart';
import '../copy/insight_copy.dart';
import '../copy/range_copy.dart';
import '../copy/templates.dart';

/// The periods the Insights screen can look back over.
enum InsightsPeriod {
  week(7, '7D'),
  twoWeeks(14, '14D'),
  month(30, '30D'),
  quarter(90, '90D');

  const InsightsPeriod(this.days, this.label);

  final int days;

  /// Segment label, e.g. "14D".
  final String label;
}

/// The numbers on the Insights screen that have a "What is this?" sheet.
enum InsightsMetric { timeInRange, average, gmi, variability, wear }

/// One value in the metric strip, formatted.
@immutable
final class MetricValue {
  const MetricValue(this.metric, this.value, this.label, {this.suffix});

  final InsightsMetric metric;

  /// e.g. "146", or "–" without data.
  final String value;
  final String? suffix;
  final String label;

  @override
  bool operator ==(Object other) =>
      other is MetricValue &&
      other.metric == metric &&
      other.value == value &&
      other.suffix == suffix &&
      other.label == label;

  @override
  int get hashCode => Object.hash(metric, value, suffix, label);

  @override
  String toString() => '$label: $value${suffix ?? ''}';
}

/// Everything the Insights screen shows for one period, already formatted.
/// Built by [InsightsView.compute], a pure function of the data.
@immutable
final class InsightsView {
  const InsightsView({
    required this.period,
    required this.unit,
    required this.range,
    required this.hasData,
    required this.timeInRange,
    required this.timeInRangeValue,
    required this.rangeCaption,
    this.rangeGoal,
    required this.timeInRangeSemantics,
    required this.legend,
    required this.metrics,
    required this.earlyEstimate,
    required this.agp,
    required this.agpTimeLabels,
    required this.agpBandLabels,
    required this.agpSemantics,
    required this.overnight,
    required this.patterns,
    required this.basis,
    required this.footer,
    this.readTriggers = const [],
  });

  /// Computes the screen for the [period] ending at [now]. [series] must
  /// cover at least that period (and the 14 days before [now], which the
  /// week-over-week pattern compares).
  factory InsightsView.compute({
    required GlucoseSeries series,
    required InsightsPeriod period,
    required DateTime now,
    AppSettings settings = const AppSettings(),
    Iterable<MealEntry> meals = const [],
    Iterable<ActivityEntry> activities = const [],
    Iterable<ActivitySample> samples = const [],
    bool use24h = true,
  }) {
    final range = settings.targetRange;
    final f = Formats(unit: settings.unit, use24h: use24h);
    final copy = InsightCopy(f);
    final span = TimeRange(now.subtract(Duration(days: period.days)), now);
    final stats = GlucoseStats.of(series, span, range: range);
    final tir = stats.timeInRanges;
    final hasData = stats.hasData;
    String pct(double fraction) => hasData ? f.percent(fraction) : '–';

    final agp = AgpProfile.of(series, span);
    final bins = [for (final b in agp.bins) ?b];

    return InsightsView(
      period: period,
      unit: settings.unit,
      range: range,
      hasData: hasData,
      timeInRange: tir,
      timeInRangeValue: hasData ? '${(tir.inRange * 100).round()}' : '–',
      rangeCaption: fill(Templates.insightsRange, {
        'low': f.value(range.low),
        'high': f.glucose(range.high),
      }),
      rangeGoal: RangeCopy(f).inRangeGoal(settings.rangePreset),
      timeInRangeSemantics: fill(Templates.insightsTirSemantics, {
        'share': pct(tir.inRange),
        'low': f.value(range.low),
        'high': f.glucose(range.high),
      }),
      legend: [
        fill(Templates.legendVeryLow, {'share': pct(tir.veryLow)}),
        fill(Templates.legendLow, {'share': pct(tir.low)}),
        fill(Templates.legendHigh, {'share': pct(tir.high)}),
        fill(Templates.legendVeryHigh, {'share': pct(tir.veryHigh)}),
      ],
      metrics: _metrics(stats, f),
      earlyEstimate: hasData && stats.isEarlyEstimate
          ? copy.earlyEstimate
          : null,
      agp: bins,
      agpTimeLabels: [f.hourMinute(0), f.hourMinute(12), f.hourMinute(24)],
      agpBandLabels: (f.value(range.low), f.value(range.high)),
      agpSemantics: fill(Templates.typicalDaySemantics, {
        'days': '${period.days}',
        'low': f.value(range.low),
        'high': f.glucose(range.high),
      }),
      overnight: _overnight(series, span, now, range, f, samples),
      readTriggers: ReadTrigger.forPeriod(stats),
      patterns: hasData
          ? [
              for (final i in buildInsights(
                series: series,
                now: now,
                meals: meals,
                activities: activities,
                samples: samples,
                range: range,
                days: period.days,
              ))
                copy.insight(i),
            ]
          : const [],
      basis: fill(
        hasData ? Templates.insightsBasis : Templates.insightsNoData,
        {'days': '${period.days}'},
      ),
      footer: copy.footer,
    );
  }

  final InsightsPeriod period;
  final GlucoseUnit unit;
  final TargetRange range;

  /// False when the period has no sensor readings at all.
  final bool hasData;

  /// Fractions of time in each band, for the range bar.
  final TimeInRanges timeInRange;

  /// e.g. "74", shown large with a "%".
  final String timeInRangeValue;

  /// e.g. "in range 70 to 180 mg/dL".
  final String rangeCaption;

  /// The published time in range goal for the chosen preset, e.g.
  /// "Published goal for this range: over 70%"; null without one.
  final String? rangeGoal;
  final String timeInRangeSemantics;

  /// Very low, low, high and very high shares, e.g. "Low 1%".
  final List<String> legend;

  /// Average, GMI, variability and wear.
  final List<MetricValue> metrics;

  /// The early-estimate line, when the period is short or has little data.
  final String? earlyEstimate;

  /// Typical-day buckets with data, in order of time of day.
  final List<AgpBin> agp;
  final List<String> agpTimeLabels;

  /// The band edges in the person's unit, low then high.
  final (String, String) agpBandLabels;
  final String agpSemantics;

  /// What the period shows that a read could be about; see `ReadTrigger`.
  final List<String> readTriggers;

  /// One or two sentences about the nights, or null without night data.
  final String? overnight;

  /// Patterns found in the period, highest priority first.
  final List<InsightText> patterns;

  /// e.g. "Based on sensor data from the last 14 days."
  final String basis;

  /// The "not medical advice" line.
  final String footer;

  /// Typical-day chart has enough to draw.
  bool get hasAgp => agp.length >= 2;

  /// The "What is this?" text for [metric].
  InsightText info(InsightsMetric metric) => metricInfo(
    metric,
    range: range,
    formats: Formats(unit: unit),
  );

  @override
  bool operator ==(Object other) =>
      other is InsightsView &&
      other.period == period &&
      other.unit == unit &&
      other.range == range &&
      other.hasData == hasData &&
      other.timeInRange == timeInRange &&
      other.timeInRangeValue == timeInRangeValue &&
      other.rangeCaption == rangeCaption &&
      other.rangeGoal == rangeGoal &&
      _listEq(other.legend, legend) &&
      _listEq(other.metrics, metrics) &&
      other.earlyEstimate == earlyEstimate &&
      _listEq(other.agp, agp) &&
      _listEq(other.agpTimeLabels, agpTimeLabels) &&
      other.agpBandLabels == agpBandLabels &&
      other.overnight == overnight &&
      _listEq(other.patterns, patterns) &&
      other.basis == basis;

  @override
  int get hashCode => Object.hash(
    period,
    unit,
    range,
    timeInRangeValue,
    Object.hashAll(metrics),
    earlyEstimate,
    agp.length,
    overnight,
    Object.hashAll(patterns),
    basis,
  );
}

bool _listEq<T>(List<T> a, List<T> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

List<MetricValue> _metrics(GlucoseStats stats, Formats f) {
  const none = '–';
  final mean = stats.meanMgdl, gmi = stats.gmiPercent, cv = stats.cvPercent;
  return [
    MetricValue(
      InsightsMetric.average,
      mean == null ? none : f.value(mean),
      Templates.tileAverage,
    ),
    MetricValue(
      InsightsMetric.gmi,
      gmi == null ? none : gmi.toStringAsFixed(1),
      Templates.tileGmi,
      suffix: gmi == null ? null : '%',
    ),
    MetricValue(
      InsightsMetric.variability,
      cv == null ? none : '${cv.round()}',
      Templates.tileVariability,
      suffix: cv == null ? null : '%',
    ),
    MetricValue(
      InsightsMetric.wear,
      '${(stats.coverage * 100).round()}',
      Templates.tileWear,
      suffix: '%',
    ),
  ];
}

/// Nights (as in [nightOf]) that end inside [span], combined: time in
/// range and average weighted by time, and how many had a low.
String? _overnight(
  GlucoseSeries series,
  TimeRange span,
  DateTime now,
  TargetRange range,
  Formats f, [
  Iterable<ActivitySample> samples = const [],
]) {
  var covered = 0;
  var inRange = 0;
  var sum = 0.0;
  var nights = 0;
  var withLows = 0;
  final first = startOfDay(span.start.toLocal());
  for (var i = 0; ; i++) {
    final date = DateTime(first.year, first.month, first.day + i);
    final night = nightOf(date);
    if (night.start.isAfter(now)) break;
    if (night.end.isBefore(span.start) || night.start.isBefore(span.start)) {
      continue;
    }
    final summary = NightSummary.of(series, date, range: range, until: now);
    final s = summary.stats;
    if (s.coverage < InsightThresholds.sampleMinCoverage ||
        s.meanMgdl == null) {
      continue;
    }
    final ms = s.covered.inMilliseconds;
    nights++;
    if (summary.lows.isNotEmpty) withLows++;
    covered += ms;
    inRange += s.timeInBands[GlucoseBand.inRange]!.inMilliseconds;
    sum += s.meanMgdl! * ms;
  }
  if (nights == 0) return null;
  return [
    fill(Templates.overnightBody, {
      'from': f.hourMinute(MetricThresholds.nightStartHour),
      'to': f.hourMinute(MetricThresholds.nightEndHour),
      'nights': f.count(nights, 'night', 'nights'),
      'tir': f.percent(inRange / covered),
      'mean': f.glucose(sum / covered),
    }),
    fill(Templates.overnightLows, {
      'low': f.glucose(range.low),
      'minutes': '${MetricThresholds.lowMinDuration.inMinutes}',
      'count': '$withLows',
    }),
    ?_asleep(series, span, now, range, f, samples),
  ].join(' ');
}

/// Glucose while asleep, from imported sleep; null without sleep blocks
/// that have readings.
String? _asleep(
  GlucoseSeries series,
  TimeRange span,
  DateTime now,
  TargetRange range,
  Formats f,
  Iterable<ActivitySample> samples,
) {
  // A night is one session, however many stages the store wrote it as.
  final inSpan = [
    for (final n in sleepSessions(samples))
      if (!n.start.isBefore(span.start) && n.start.isBefore(now)) ...n.blocks,
  ];
  final s = SleepGlucose.of(series, inSpan, range: range, until: now);
  if (!s.hasGlucose || s.sessions.isEmpty) return null;
  final nights = s.sessions.length;
  final perNight = Duration(minutes: (s.asleep.inMinutes / nights).round());
  final h = perNight.inHours, m = perNight.inMinutes - h * 60;
  return fill(Templates.sleepBody, {
    'nights': f.count(nights, 'night', 'nights'),
    'asleep': m == 0 ? '$h h' : '$h h $m min',
    'tir': f.percent(s.inRange!),
    'mean': f.glucose(s.meanMgdl!),
  });
}

/// The "What is this?" sheet text for [metric], with the numbers taken
/// from the thresholds so it cannot drift from the code.
InsightText metricInfo(
  InsightsMetric metric, {
  TargetRange range = TargetRange.standard,
  Formats formats = const Formats(),
}) {
  final f = formats;
  final cap = f.duration(MetricThresholds.maxSampleWeight);
  return switch (metric) {
    InsightsMetric.timeInRange => InsightText(
      Templates.infoTirTitle,
      fill(Templates.infoTir, {
        'low': f.glucose(range.low),
        'high': f.glucose(range.high),
        'veryLow': f.glucose(range.veryLow),
        'veryHigh': f.glucose(range.veryHigh),
        'cap': cap,
      }),
    ),
    InsightsMetric.average => const InsightText(
      Templates.infoAverageTitle,
      Templates.infoAverage,
    ),
    InsightsMetric.gmi => InsightText(
      Templates.infoGmiTitle,
      fill(Templates.infoGmi, {
        'intercept': '${MetricThresholds.gmiIntercept}',
        'slope': '${MetricThresholds.gmiSlope}',
      }),
    ),
    InsightsMetric.variability => const InsightText(
      Templates.infoVariabilityTitle,
      Templates.infoVariability,
    ),
    InsightsMetric.wear => InsightText(
      Templates.infoWearTitle,
      fill(Templates.infoWear, {'cap': cap}),
    ),
  };
}
