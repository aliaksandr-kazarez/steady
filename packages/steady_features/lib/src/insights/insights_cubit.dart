import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:meta/meta.dart';
import 'package:steady_core/steady_core.dart';

import 'insights_inputs.dart';
import 'insights_view.dart';

@immutable
final class InsightsState {
  const InsightsState({required this.period, this.view});

  final InsightsPeriod period;

  /// Null until the first computation for [period] is done.
  final InsightsView? view;

  bool get loading => view == null || view!.period != period;

  @override
  bool operator ==(Object other) =>
      other is InsightsState && other.period == period && other.view == view;

  @override
  int get hashCode => Object.hash(period, view);
}

/// The Insights tab: picks a period, reads its data and turns it into an
/// [InsightsView]. Recomputes when readings, logs or settings change.
final class InsightsCubit extends Cubit<InsightsState> {
  InsightsCubit({
    required this.inputs,
    InsightsPeriod initial = InsightsPeriod.twoWeeks,
    this.use24h = true,
  }) : super(InsightsState(period: initial));

  final InsightsInputs inputs;
  final bool use24h;
  StreamSubscription<void>? _sub;
  int _generation = 0;

  /// The week-over-week pattern compares the last 14 days, so at least
  /// this much is read whatever the period.
  static const minimumSpan = Duration(days: 15);

  /// Starts watching for changes and computes the first view.
  Future<void> start() {
    _sub ??= inputs.changes().listen((_) => refresh());
    return refresh();
  }

  Future<void> select(InsightsPeriod period) {
    if (period == state.period) return Future.value();
    emit(InsightsState(period: period, view: state.view));
    return refresh();
  }

  /// Reads and computes again for the current period.
  Future<void> refresh() async {
    final generation = ++_generation;
    final period = state.period;
    final now = inputs.clock();
    var back = Duration(days: period.days);
    if (back < minimumSpan) back = minimumSpan;
    final data = await inputs.load(TimeRange(now.subtract(back), now));
    if (isClosed || generation != _generation) return;
    final view = InsightsView.compute(
      series: data.series,
      period: period,
      now: now,
      settings: data.settings,
      meals: data.meals,
      activities: data.activities,
      samples: data.samples,
      use24h: use24h,
    );
    emit(InsightsState(period: period, view: view));
  }

  @override
  Future<void> close() async {
    await _sub?.cancel();
    return super.close();
  }
}
