import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:meta/meta.dart';
import 'package:steady_core/steady_core.dart';

import '../copy/formats.dart';
import '../copy/insight_copy.dart';
import '../copy/templates.dart';
import '../report/clinic_report.dart';
import '../report/report_cubit.dart';
import 'insights_inputs.dart';

/// The weekly summary as text, ready for the screen and the PDF.
@immutable
final class WeeklyReport {
  const WeeklyReport({
    required this.weekStart,
    required this.heading,
    required this.dateLine,
    required this.unitNote,
    required this.rows,
    required this.patterns,
    required this.methodology,
    required this.footer,
    required this.created,
    this.soFar,
  });

  final DateTime weekStart;

  /// "Last week", "This week" or "Week of 9 Nov".
  final String heading;

  /// e.g. "23 Nov to 29 Nov 2026".
  final String dateLine;

  /// Set for the current week, e.g. "So far, up to 09:41 today."
  final String? soFar;

  /// e.g. "Glucose in mg/dL."
  final String unitNote;
  final List<LabeledValue> rows;
  final List<InsightText> patterns;
  final List<InsightText> methodology;
  final String footer;

  /// e.g. "Created on 30 Nov 2026."
  final String created;

  String get title => Templates.weeklyPdfTitle;
  String get numbersTitle => Templates.weeklyNumbers;
  String get patternsTitle => Templates.weeklyPatterns;
  String get methodologyTitle => Templates.weeklyMethodology;

  /// e.g. "steady-week-2026-11-23.pdf".
  String get fileName {
    String two(int n) => n.toString().padLeft(2, '0');
    final d = weekStart.toLocal();
    return 'steady-week-${d.year}-${two(d.month)}-${two(d.day)}.pdf';
  }

  @override
  bool operator ==(Object other) =>
      other is WeeklyReport &&
      other.weekStart == weekStart &&
      other.heading == heading &&
      other.dateLine == dateLine &&
      other.soFar == soFar &&
      other.unitNote == unitNote &&
      _eq(other.rows, rows) &&
      _eq(other.patterns, patterns) &&
      _eq(other.methodology, methodology) &&
      other.footer == footer &&
      other.created == created;

  @override
  int get hashCode => Object.hash(
    weekStart,
    heading,
    dateLine,
    soFar,
    Object.hashAll(rows),
    Object.hashAll(patterns),
  );

  /// Builds the report for the week starting at local midnight
  /// [weekStart], as of [now].
  factory WeeklyReport.compute({
    required InsightsData data,
    required DateTime weekStart,
    required DateTime now,
    bool use24h = true,
  }) {
    final s = data.settings;
    final f = Formats(unit: s.unit, use24h: use24h);
    final copy = InsightCopy(f);
    final summary = WeeklySummary.of(
      series: data.series,
      weekStart: weekStart,
      clock: () => now,
      meals: data.meals,
      activities: data.activities,
      samples: data.samples,
      range: s.targetRange,
    );
    final thisWeek = mondayOf(now);
    final start = startOfDay(weekStart.toLocal());
    final lastDay = DateTime(start.year, start.month, start.day + 6);
    return WeeklyReport(
      weekStart: start,
      heading: start == thisWeek
          ? Templates.weeklyThisWeek
          : start == _addDays(thisWeek, -7)
          ? Templates.weeklyLastWeek
          : fill(Templates.weeklyWeekOf, {'date': f.dayMonth(start)}),
      dateLine: fill(Templates.weeklyDates, {
        'start': start.month == lastDay.month && start.year == lastDay.year
            ? '${start.day}'
            : start.year == lastDay.year
            ? f.dayMonth(start)
            : f.date(start),
        'end': f.date(lastDay),
      }),
      soFar: summary.isComplete
          ? null
          : fill(Templates.weeklySoFar, {'time': f.time(now)}),
      unitNote: fill(Templates.weeklyUnits, {'unit': s.unit.label}),
      rows: copy.weeklyRows(summary, range: s.targetRange),
      patterns: [for (final i in summary.insights) copy.insight(i)],
      methodology: copy.methodology(range: s.targetRange),
      footer: copy.footer,
      created: fill(Templates.weeklyCreated, {'date': f.date(now)}),
    );
  }
}

bool _eq<T>(List<T> a, List<T> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

DateTime _addDays(DateTime day, int n) =>
    DateTime(day.year, day.month, day.day + n);

/// Local midnight of the Monday of [t]'s week.
DateTime mondayOf(DateTime t) {
  final d = startOfDay(t.toLocal());
  return _addDays(d, -(d.weekday - DateTime.monday));
}

/// Hands a file to the platform share sheet.
abstract interface class ReportSharer {
  Future<void> share(
    List<int> bytes, {
    required String fileName,
    required String subject,
  });
}

@immutable
final class WeeklyState {
  const WeeklyState({
    required this.weekStart,
    this.report,
    this.canNext = false,
    this.sharing = false,
    this.shareError,
  });

  final DateTime weekStart;

  /// Null while the week loads.
  final WeeklyReport? report;
  final bool canNext;
  final bool sharing;

  /// Set when the last share failed.
  final String? shareError;

  bool get loading => report == null || report!.weekStart != weekStart;

  WeeklyState copyWith({
    WeeklyReport? report,
    bool? sharing,
    String? Function()? shareError,
  }) => WeeklyState(
    weekStart: weekStart,
    report: report ?? this.report,
    canNext: canNext,
    sharing: sharing ?? this.sharing,
    shareError: shareError != null ? shareError() : this.shareError,
  );

  @override
  bool operator ==(Object other) =>
      other is WeeklyState &&
      other.weekStart == weekStart &&
      other.report == report &&
      other.canNext == canNext &&
      other.sharing == sharing &&
      other.shareError == shareError;

  @override
  int get hashCode =>
      Object.hash(weekStart, report, canNext, sharing, shareError);
}

/// The weekly summary page: one Monday-to-Sunday week at a time, starting
/// with the last complete week, and sharing that week as a glucose
/// report PDF.
final class WeeklySummaryCubit extends Cubit<WeeklyState> {
  WeeklySummaryCubit({
    required this.inputs,
    required this.render,
    required this.sharer,
    required this.sourceName,
    this.use24h = true,
  }) : super(_at(_addDays(mondayOf(inputs.clock()), -7), inputs.clock()));

  final InsightsInputs inputs;
  final ClinicReportRenderer render;
  final ReportSharer sharer;
  final SourceNamer sourceName;
  final bool use24h;
  InsightsData? _data;
  StreamSubscription<void>? _sub;
  int _generation = 0;

  /// How many weeks back the pager goes.
  static const maxWeeksBack = 52;

  static WeeklyState _at(DateTime weekStart, DateTime now, [WeeklyReport? r]) =>
      WeeklyState(
        weekStart: weekStart,
        report: r,
        canNext: weekStart.isBefore(mondayOf(now)),
      );

  bool get canPrevious => !state.weekStart.isBefore(
    _addDays(mondayOf(inputs.clock()), -7 * maxWeeksBack),
  );

  Future<void> start() {
    _sub ??= inputs.changes().listen((_) => refresh());
    return refresh();
  }

  Future<void> previous() => canPrevious ? _go(-7) : Future.value();

  Future<void> next() => state.canNext ? _go(7) : Future.value();

  Future<void> _go(int days) {
    emit(_at(_addDays(state.weekStart, days), inputs.clock(), state.report));
    return refresh();
  }

  Future<void> refresh() async {
    final generation = ++_generation;
    final weekStart = state.weekStart;
    final now = inputs.clock();
    final end = _addDays(weekStart, 7);
    // The patterns look 14 days back from the end of the week.
    final data = await inputs.load(
      TimeRange(_addDays(weekStart, -14), end.isBefore(now) ? end : now),
    );
    if (isClosed || generation != _generation) return;
    _data = data;
    final report = WeeklyReport.compute(
      data: data,
      weekStart: weekStart,
      now: now,
      use24h: use24h,
    );
    emit(state.copyWith(report: report));
  }

  /// Renders the current week as a glucose report and opens the share
  /// sheet.
  Future<void> share() async {
    final data = _data;
    if (data == null || state.loading || state.sharing) return;
    emit(state.copyWith(sharing: true, shareError: () => null));
    try {
      final now = inputs.clock();
      final end = _addDays(state.weekStart, 7);
      final report = ClinicReport.compute(
        data: data,
        period: TimeRange(state.weekStart, end.isBefore(now) ? end : now),
        now: now,
        sourceName: sourceName(data.settings.activeSource),
        use24h: use24h,
      );
      final bytes = await render(report);
      await sharer.share(
        bytes,
        fileName: report.fileName,
        subject: report.subject,
      );
      if (!isClosed) emit(state.copyWith(sharing: false));
    } on Object {
      if (!isClosed) {
        emit(
          state.copyWith(
            sharing: false,
            shareError: () => Templates.weeklyShareFailed,
          ),
        );
      }
    }
  }

  @override
  Future<void> close() async {
    await _sub?.cancel();
    return super.close();
  }
}
