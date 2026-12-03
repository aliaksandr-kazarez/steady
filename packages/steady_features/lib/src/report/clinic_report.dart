import 'dart:math' as math;

import 'package:meta/meta.dart';
import 'package:steady_core/steady_core.dart';

import '../copy/formats.dart';
import '../copy/insight_copy.dart';
import '../copy/templates.dart';
import '../insights/insights_inputs.dart';

/// One band of the time in ranges bar, highest first.
@immutable
final class ReportBandRow {
  const ReportBandRow({
    required this.band,
    required this.label,
    required this.limits,
    required this.fraction,
    required this.percent,
    required this.perDay,
  });

  final GlucoseBand band;

  /// "Very high".
  final String label;

  /// "Above 250", "70 to 180", "Below 54".
  final String limits;
  final double fraction;

  /// "16%".
  final String percent;

  /// "3 h 53 min a day".
  final String perDay;
}

/// One row of the statistics table.
@immutable
final class ReportStatRow {
  const ReportStatRow(this.label, this.note, this.value, this.before);

  final String label;
  final String note;
  final String value;

  /// The same figure for the period before, or "–" without data there.
  final String before;
}

/// One part of the day in the time of day table.
@immutable
final class ReportDayPart {
  const ReportDayPart({
    required this.name,
    required this.hours,
    required this.median,
    required this.inRange,
    required this.below,
    required this.above,
  });

  /// "Night".
  final String name;

  /// "00:00 to 06:00".
  final String hours;
  final String median;
  final String inRange;

  final String below;
  final String above;
}

/// A run of readings without a gap, for a day chart: minutes from local
/// midnight and values in mg/dL.
typedef TracePoint = ({double minute, double mgdl});

/// One local day: its row in the table and, for the most recent days, the
/// small chart.
@immutable
final class ReportDay {
  const ReportDay({
    required this.date,
    required this.label,
    required this.tableDate,
    required this.hasData,
    required this.sensor,
    required this.average,
    required this.lowest,
    required this.highest,
    required this.bands,
    required this.bandFractions,
    required this.meals,
    required this.inRange,
    this.trace,
    this.mealMinutes = const [],
    this.activity = const [],
  });

  /// Local midnight.
  final DateTime date;

  /// "Thu 19", over the small chart.
  final String label;

  /// "Thu 19 Nov", in the tables.
  final String tableDate;
  final bool hasData;

  /// "96%".
  final String sensor;

  /// Bare values in the person's unit, or "–".
  final String average;
  final String lowest;
  final String highest;

  /// Very low, low, in range, high, very high: "12%", or "–" for none.
  final List<String> bands;
  final List<double> bandFractions;

  /// Logged meals that day.
  final int meals;

  /// "84%", under the small chart.
  final String inRange;

  /// Runs of readings for the small chart; null for days without one.
  final List<List<TracePoint>>? trace;

  /// Minutes from midnight of each logged meal.
  final List<double> mealMinutes;

  /// Logged activity as minutes from midnight, clipped to the day.
  final List<({double from, double to})> activity;
}

/// One row of the highs and lows table.
@immutable
final class ReportStretchRow {
  const ReportStretchRow({
    required this.kind,
    required this.date,
    required this.band,
    required this.start,
    required this.length,
    required this.extreme,
  });

  final StretchKind kind;
  final String date;

  /// "Below 70" or "Above 250".
  final String band;
  final String start;
  final String length;
  final String extreme;
}

/// The glucose report for one period, worked out and worded, ready to lay
/// out as a PDF. Charts get their numbers in mg/dL with the limits to draw;
/// everything else is text.
@immutable
final class ClinicReport {
  const ClinicReport({
    required this.period,
    required this.dayCount,
    required this.hasData,
    required this.unit,
    required this.range,
    required this.title,
    required this.created,
    required this.periodLine,
    required this.dateLine,
    required this.detailLine,
    required this.bands,
    required this.statsSub,
    required this.stats,
    required this.hasBefore,
    required this.use24h,
    required this.early,
    required this.patternSub,
    required this.agp,
    required this.dayParts,
    required this.daysTitle,
    required this.views,
    required this.days,
    required this.stretchSub,
    required this.stretches,
    required this.stretchMore,
    required this.tableSub,
    required this.total,
    required this.methodology,
    required this.fileName,
    required this.subject,
  });

  /// How many of the most recent days get a small chart.
  static const maxViews = 14;

  /// The highs and lows table lists at most the latest this many.
  static const maxStretches = 40;

  /// Works out the report for [period] from [data], which must also hold
  /// the period of the same length just before it for the comparison.
  /// [sourceName] says where readings came from.
  factory ClinicReport.compute({
    required InsightsData data,
    required TimeRange period,
    required DateTime now,
    String? sourceName,
    bool use24h = true,
  }) {
    final s = data.settings;
    final range = s.targetRange;
    final f = Formats(unit: s.unit, use24h: use24h);
    final firstDay = startOfDay(period.start.toLocal());
    final lastDay = startOfDay(
      period.end.subtract(const Duration(milliseconds: 1)).toLocal(),
    );
    final dates = [
      for (
        var d = firstDay;
        !d.isAfter(lastDay);
        d = DateTime(d.year, d.month, d.day + 1)
      )
        d,
    ];
    final dayCount = dates.length;
    final before = TimeRange(
      DateTime(firstDay.year, firstDay.month, firstDay.day - dayCount),
      firstDay,
    );
    final stats = GlucoseStats.of(data.series, period, range: range);
    final prev = GlucoseStats.of(data.series, before, range: range);
    final tir = stats.timeInRanges;
    final dash = '–';
    // Shares that round to 0 but are not: "<1%".
    String share(double v) => v > 0 && v < 0.005 ? '<1%' : f.percent(v);

    String dateSpan(DateTime from, DateTime to) {
      final a = from.toLocal(), b = to.toLocal();
      return fill(Templates.reportDates, {
        'start': a.year != b.year
            ? f.date(a)
            : a.month != b.month
            ? f.dayMonth(a)
            : '${a.day}',
        'end': f.date(b),
      });
    }

    // Time in ranges, highest band first.
    String limitsOf(GlucoseBand b) => switch (b) {
      GlucoseBand.veryHigh => fill(Templates.reportAbove, {
        'value': f.value(range.veryHigh),
      }),
      GlucoseBand.high => fill(Templates.reportBetween, {
        'from': f.value(_next(range.high, s.unit)),
        'to': f.value(range.veryHigh),
      }),
      GlucoseBand.inRange => fill(Templates.reportBetween, {
        'from': f.value(range.low),
        'to': f.value(range.high),
      }),
      GlucoseBand.low => fill(Templates.reportBetween, {
        'from': f.value(range.veryLow),
        'to': f.value(_previous(range.low, s.unit)),
      }),
      GlucoseBand.veryLow => fill(Templates.reportBelow, {
        'value': f.value(range.veryLow),
      }),
    };
    final bands = [
      for (final b in GlucoseBand.values.reversed)
        ReportBandRow(
          band: b,
          label: _bandLabel(b),
          limits: limitsOf(b),
          fraction: tir.of(b),
          percent: share(tir.of(b)),
          perDay: fill(Templates.reportPerDay, {
            'time': f.duration(
              Duration(seconds: (tir.of(b) * Duration.secondsPerDay).round()),
            ),
          }),
        ),
    ];

    String or(double? v, String Function(double) show) =>
        v == null ? dash : show(v);
    String pct1(double v) => f.percentValue(v);
    final statRows = [
      ReportStatRow(
        Templates.reportAverage,
        s.unit.label,
        or(stats.meanMgdl, f.value),
        or(prev.meanMgdl, f.value),
      ),
      ReportStatRow(
        Templates.reportGmi,
        Templates.reportGmiNote,
        or(stats.gmiPercent, pct1),
        or(prev.gmiPercent, pct1),
      ),
      ReportStatRow(
        Templates.reportCv,
        Templates.reportCvNote,
        or(stats.cvPercent, pct1),
        or(prev.cvPercent, pct1),
      ),
      ReportStatRow(
        Templates.reportSd,
        s.unit.label,
        or(stats.sdMgdl, f.value),
        or(prev.sdMgdl, f.value),
      ),
      ReportStatRow(
        Templates.reportSensor,
        Templates.reportSensorNote,
        pct1(stats.coverage * 100),
        prev.hasData ? pct1(prev.coverage * 100) : dash,
      ),
      ReportStatRow(
        Templates.reportTir,
        f.span(range.low, range.high),
        stats.hasData ? f.percent(tir.inRange) : dash,
        prev.hasData ? f.percent(prev.timeInRanges.inRange) : dash,
      ),
    ];

    // Time of day.
    final partNames = [
      Templates.reportNight,
      Templates.reportMorning,
      Templates.reportAfternoon,
      Templates.reportEvening,
    ];
    final parts = dayPartStats(data.series, period, range: range);
    final dayParts = [
      for (final (i, p) in parts.indexed)
        ReportDayPart(
          name: partNames[i],
          hours: fill(Templates.reportBetween, {
            'from': f.hourMinute(p.startHour),
            'to': f.hourMinute(p.endHour % 24),
          }),
          median: or(p.medianMgdl, f.value),
          inRange: p.hasData ? f.percent(p.timeInRanges.inRange) : dash,
          below: p.hasData ? share(p.timeInRanges.belowRange) : dash,
          above: p.hasData ? share(p.timeInRanges.aboveRange) : dash,
        ),
    ];

    // Days.
    final viewFrom = dayCount - maxViews;
    final days = <ReportDay>[];
    for (final (i, d) in dates.indexed) {
      final next = DateTime(d.year, d.month, d.day + 1);
      final span = TimeRange(
        d.isBefore(period.start) ? period.start : d,
        next.isAfter(period.end) ? period.end : next,
      );
      final ds = GlucoseStats.of(data.series, span, range: range);
      final dt = ds.timeInRanges;
      final meals = [
        for (final m in data.meals)
          if (!m.time.isBefore(d) && m.time.isBefore(next)) m,
      ];
      final withView = i >= viewFrom;
      double minuteOf(DateTime t) => t.toLocal().difference(d).inSeconds / 60.0;
      days.add(
        ReportDay(
          date: d,
          label: '${_weekdays[d.weekday - 1]} ${d.day}',
          tableDate: '${_weekdays[d.weekday - 1]} ${f.dayMonth(d)}',
          hasData: ds.hasData,
          sensor: f.percent(ds.coverage),
          average: or(ds.meanMgdl, f.value),
          lowest: or(ds.minMgdl, f.value),
          highest: or(ds.maxMgdl, f.value),
          bands: [
            for (final b in GlucoseBand.values)
              ds.hasData && dt.of(b) > 0 ? share(dt.of(b)) : dash,
          ],
          bandFractions: [for (final b in GlucoseBand.values) dt.of(b)],
          meals: meals.length,
          inRange: ds.hasData ? f.percent(dt.inRange) : dash,
          trace: withView ? _trace(data.series, span, d) : null,
          mealMinutes: withView
              ? [for (final m in meals) minuteOf(m.time)]
              : const [],
          activity: withView
              ? [
                  for (final a in data.activities)
                    if (a.end.isAfter(d) && a.time.isBefore(next))
                      (
                        from: minuteOf(a.time.isBefore(d) ? d : a.time),
                        to: minuteOf(a.end.isAfter(next) ? next : a.end),
                      ),
                ]
              : const [],
        ),
      );
    }

    // Highs and lows, oldest first; the most recent when there are many.
    final found = detectStretches(data.series, period, range: range);
    final stretches = [
      for (final st in found.skip(math.max(0, found.length - maxStretches)))
        ReportStretchRow(
          kind: st.kind,
          date: () {
            final l = st.span.start.toLocal();
            return '${_weekdays[l.weekday - 1]} ${f.dayMonth(l)}';
          }(),
          band: st.kind == StretchKind.belowRange
              ? fill(Templates.reportBelow, {'value': f.value(range.low)})
              : fill(Templates.reportAbove, {'value': f.value(range.veryHigh)}),
          start: f.time(st.span.start),
          length: f.duration(st.duration),
          extreme: f.value(st.extremeMgdl),
        ),
    ];

    final views = days.where((d) => d.trace != null).length;
    final created = fill(Templates.reportCreated, {'date': f.date(now)});
    String two(int n) => n.toString().padLeft(2, '0');
    final dates2 = dateSpan(firstDay, lastDay);
    return ClinicReport(
      period: period,
      dayCount: dayCount,
      hasData: stats.hasData,
      unit: s.unit,
      range: range,
      title: Templates.reportTitle,
      created: created,
      periodLine: fill(Templates.reportPeriod, {
        'days': '$dayCount',
        'dates': dates2,
      }),
      dateLine: dates2,
      detailLine: [
        ?sourceName,
        s.unit.label,
        fill(Templates.reportRange, {'span': f.span(range.low, range.high)}),
      ].join('  ·  '),
      bands: bands,
      statsSub: prev.hasData
          ? fill(Templates.reportStatsSub, {
              'days': '$dayCount',
              'dates': dateSpan(
                before.start,
                DateTime(firstDay.year, firstDay.month, firstDay.day - 1),
              ),
            })
          : fill(Templates.reportStatsNoBefore, {'days': '$dayCount'}),
      stats: statRows,
      hasBefore: prev.hasData,
      use24h: use24h,
      early:
          stats.hasData &&
              (dayCount < MetricThresholds.sufficientPeriod.inDays ||
                  stats.coverage < MetricThresholds.sufficientCoverage)
          ? fill(Templates.reportEarly, {
              'days': '${MetricThresholds.sufficientPeriod.inDays}',
              'coverage': f.percent(MetricThresholds.sufficientCoverage),
            })
          : null,
      patternSub: fill(Templates.reportPatternSub, {'days': '$dayCount'}),
      agp: AgpProfile.of(data.series, period),
      dayParts: dayParts,
      daysTitle: dayCount > maxViews
          ? fill(Templates.reportLastDaysTitle, {'days': '$views'})
          : Templates.reportDaysTitle,
      views: [
        for (final d in days)
          if (d.trace != null) d,
      ],
      days: days,
      stretchSub: fill(Templates.reportStretchSub, {
        'low': f.glucose(range.low),
        'veryHigh': f.glucose(range.veryHigh),
        'min': f.duration(MetricThresholds.lowMinDuration),
      }),
      stretches: stretches,
      stretchMore: found.length > maxStretches
          ? fill(Templates.reportStretchMore, {
              'count': '${found.length - maxStretches}',
            })
          : null,
      tableSub: fill(Templates.reportTableSub, {'unit': s.unit.label}),
      total: ReportDay(
        date: firstDay,
        label: '',
        tableDate: fill(Templates.reportTotal, {'days': '$dayCount'}),
        hasData: stats.hasData,
        sensor: f.percent(stats.coverage),
        average: or(stats.meanMgdl, f.value),
        lowest: or(stats.minMgdl, f.value),
        highest: or(stats.maxMgdl, f.value),
        bands: [
          for (final b in GlucoseBand.values)
            stats.hasData && tir.of(b) > 0 ? share(tir.of(b)) : dash,
        ],
        bandFractions: [for (final b in GlucoseBand.values) tir.of(b)],
        meals: days.fold(0, (n, d) => n + d.meals),
        inRange: stats.hasData ? f.percent(tir.inRange) : dash,
      ),
      methodology: _methodology(f, range),
      fileName:
          'steady-report-${firstDay.year}-${two(firstDay.month)}-'
          '${two(firstDay.day)}-${dayCount}d.pdf',
      subject: '${Templates.reportFileTitle}, $dates2',
    );
  }

  final TimeRange period;
  final int dayCount;
  final bool hasData;
  final GlucoseUnit unit;
  final TargetRange range;

  final String title;

  /// "created 3 Dec 2026".
  final String created;

  /// "14 days: 20 Nov to 3 Dec 2026".
  final String periodLine;

  /// "20 Nov to 3 Dec 2026".
  final String dateLine;

  /// "LibreLinkUp  ·  mg/dL  ·  range 70 to 180 mg/dL".
  final String detailLine;

  final List<ReportBandRow> bands;
  final String statsSub;
  final List<ReportStatRow> stats;

  /// Whether the period before has readings to compare with.
  final bool hasBefore;

  /// Clock style for times drawn in the charts.
  final bool use24h;

  /// Set when the period is too short or too sparse for steady figures.
  final String? early;

  final String patternSub;
  final AgpProfile agp;
  final List<ReportDayPart> dayParts;

  final String daysTitle;

  /// The days with a small chart, oldest first.
  final List<ReportDay> views;

  /// Every day of the period, oldest first.
  final List<ReportDay> days;

  final String stretchSub;
  final List<ReportStretchRow> stretches;
  final String? stretchMore;

  final String tableSub;

  /// The whole period, as the last row of the table.
  final ReportDay total;

  final List<InsightText> methodology;

  /// "steady-report-2026-11-20-14d.pdf".
  final String fileName;

  /// "Steady glucose report, 20 Nov to 3 Dec 2026".
  final String subject;

  /// "Page 1 of 3".
  static String page(int page, int pages) =>
      fill(Templates.reportPage, {'page': '$page', 'pages': '$pages'});
}

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

String _bandLabel(GlucoseBand b) => switch (b) {
  GlucoseBand.veryHigh => Templates.reportVeryHigh,
  GlucoseBand.high => Templates.reportHigh,
  GlucoseBand.inRange => Templates.reportInRange,
  GlucoseBand.low => Templates.reportLow,
  GlucoseBand.veryLow => Templates.reportVeryLow,
};

/// The next shown value above a limit (181 after 180 in mg/dL, 10.1 after
/// 10.0 in mmol/L), so neighbouring bands don't share a number.
double _next(double mgdl, GlucoseUnit unit) =>
    unit == GlucoseUnit.mgdl ? mgdl + 1 : mgdl + 0.1 * GlucoseUnit.mgdlPerMmol;

double _previous(double mgdl, GlucoseUnit unit) =>
    unit == GlucoseUnit.mgdl ? mgdl - 1 : mgdl - 0.1 * GlucoseUnit.mgdlPerMmol;

/// Runs of readings inside [span] for a small chart, split where the data
/// has a gap longer than one reading may stand for.
List<List<TracePoint>> _trace(
  GlucoseSeries series,
  TimeRange span,
  DateTime midnight,
) {
  final gap = MetricThresholds.maxSampleWeight;
  final runs = <List<TracePoint>>[];
  DateTime? last;
  for (
    var i = series.lowerBound(span.start);
    i < series.lowerBound(span.end);
    i++
  ) {
    final r = series.readings[i];
    if (last == null || r.time.difference(last) > gap) runs.add([]);
    runs.last.add((
      minute: r.time.toLocal().difference(midnight).inSeconds / 60.0,
      mgdl: r.mgdl,
    ));
    last = r.time;
  }
  return runs;
}

List<InsightText> _methodology(Formats f, TargetRange range) {
  final shared = InsightCopy(f).methodology(range: range);
  return [
    InsightText(
      Templates.reportMethodBandsTitle,
      fill(Templates.reportMethodBands, {
        'cap': f.duration(MetricThresholds.maxSampleWeight),
        'veryLow': f.glucose(range.veryLow),
        'low': f.glucose(range.low),
        'high': f.glucose(range.high),
        'veryHigh': f.glucose(range.veryHigh),
      }),
    ),
    shared[1],
    InsightText(
      Templates.reportMethodPatternTitle,
      fill(Templates.reportMethodPattern, {
        'bin': f.duration(MetricThresholds.agpBinWidth),
        'hours': '6',
      }),
    ),
    InsightText(
      Templates.reportMethodStretchTitle,
      fill(Templates.reportMethodStretch, {
        'low': f.glucose(range.low),
        'veryHigh': f.glucose(range.veryHigh),
        'min': f.duration(MetricThresholds.lowMinDuration),
      }),
    ),
    const InsightText(
      Templates.reportMethodSourceTitle,
      Templates.reportMethodSource,
    ),
  ];
}
