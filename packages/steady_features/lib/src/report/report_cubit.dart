import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:meta/meta.dart';
import 'package:steady_core/steady_core.dart';

import '../copy/templates.dart';
import '../insights/insights_inputs.dart';
import '../insights/weekly_summary_cubit.dart';
import 'clinic_report.dart';

/// Turns a [ClinicReport] into PDF bytes, with [name] in the header when
/// given. Lives in the app, which owns the PDF layout.
typedef ClinicReportRenderer = Future<List<int>> Function(
  ClinicReport report, {
  String? name,
});

/// The source name to print for the active source, if any.
typedef SourceNamer = String? Function(SourceId? id);

/// How many days a report covers, ending today.
enum ReportLength {
  week(7, '7D'),
  twoWeeks(14, '14D'),
  month(30, '30D'),
  quarter(90, '90D');

  const ReportLength(this.days, this.label);
  final int days;
  final String label;

  /// Local midnight [days] - 1 days before [now] up to [now]: today counts
  /// as one of the days.
  TimeRange periodAt(DateTime now) {
    final today = startOfDay(now.toLocal());
    return TimeRange(
      DateTime(today.year, today.month, today.day - (days - 1)),
      now,
    );
  }
}

@immutable
final class ReportState {
  const ReportState({
    this.length = ReportLength.twoWeeks,
    this.name = '',
    this.report,
    this.sharing = false,
    this.shareError,
  });

  final ReportLength length;

  /// What the person typed for the header; never stored.
  final String name;

  /// Null while the period loads.
  final ClinicReport? report;
  final bool sharing;
  final String? shareError;

  bool get loading => report == null;
  bool get canShare => report != null && report!.hasData && !sharing;

  ReportState copyWith({
    ReportLength? length,
    String? name,
    ClinicReport? Function()? report,
    bool? sharing,
    String? Function()? shareError,
  }) => ReportState(
    length: length ?? this.length,
    name: name ?? this.name,
    report: report != null ? report() : this.report,
    sharing: sharing ?? this.sharing,
    shareError: shareError != null ? shareError() : this.shareError,
  );

  @override
  bool operator ==(Object other) =>
      other is ReportState &&
      other.length == length &&
      other.name == name &&
      identical(other.report, report) &&
      other.sharing == sharing &&
      other.shareError == shareError;

  @override
  int get hashCode => Object.hash(length, name, report, sharing, shareError);
}

/// The Share report screen: pick a period, optionally type a name, and
/// share the report as a PDF.
final class ReportCubit extends Cubit<ReportState> {
  ReportCubit({
    required this.inputs,
    required this.render,
    required this.sharer,
    required this.sourceName,
    this.use24h = true,
  }) : super(const ReportState());

  final InsightsInputs inputs;
  final ClinicReportRenderer render;
  final ReportSharer sharer;
  final SourceNamer sourceName;
  final bool use24h;
  StreamSubscription<void>? _sub;
  int _generation = 0;

  Future<void> start() {
    _sub ??= inputs.changes().listen((_) => refresh());
    return refresh();
  }

  Future<void> select(ReportLength length) {
    if (length == state.length) return Future.value();
    emit(state.copyWith(length: length, report: () => null));
    return refresh();
  }

  void setName(String name) => emit(state.copyWith(name: name));

  Future<void> refresh() async {
    final generation = ++_generation;
    final length = state.length;
    final now = inputs.clock();
    final period = length.periodAt(now);
    final first = period.start.toLocal();
    final data = await inputs.load(
      TimeRange(
        DateTime(first.year, first.month, first.day - length.days),
        now,
      ),
    );
    if (isClosed || generation != _generation) return;
    final report = ClinicReport.compute(
      data: data,
      period: period,
      now: now,
      sourceName: sourceName(data.settings.activeSource),
      use24h: use24h,
    );
    emit(state.copyWith(report: () => report));
  }

  /// Renders the report and opens the share sheet.
  Future<void> share() async {
    final report = state.report;
    if (report == null || !state.canShare) return;
    emit(state.copyWith(sharing: true, shareError: () => null));
    try {
      final name = state.name.trim();
      final bytes = await render(report, name: name.isEmpty ? null : name);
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
            shareError: () => Templates.reportShareFailed,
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
