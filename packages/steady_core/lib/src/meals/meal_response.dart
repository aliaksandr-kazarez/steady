import 'package:meta/meta.dart';

import '../insights/insight_thresholds.dart';
import '../metrics/glucose_stats.dart';
import '../metrics/json.dart';
import '../model/log_entry.dart';
import '../model/target_range.dart';
import '../model/time_range.dart';
import '../series/glucose_series.dart';

/// How large the rise after a meal was. Descriptive, by fixed thresholds
/// (see [InsightThresholds.steadyBelowMgdl]); wording lives in the copy
/// layer.
enum MealVerdict { steady, smallBump, spike }

enum MealResponseStatus {
  /// The window after the meal is still running.
  pending,

  /// The window is over and there was enough sensor data.
  complete,

  /// No level before the meal, or too little sensor data in the window.
  /// More data may still arrive and change this.
  insufficientData,
}

/// What glucose did in the [InsightThresholds.mealWindow] after a meal.
/// Numbers only. Cached in `DerivedCache` under
/// `DerivedKinds.mealResponse` by [mealId].
///
/// The verdict depends on the target range, so cached responses are
/// recomputed when the person changes it.
@immutable
final class MealResponse {
  MealResponse({
    required this.mealId,
    required DateTime mealTime,
    required this.status,
    this.baselineMgdl,
    this.peakMgdl,
    DateTime? peakAt,
    this.valueAt2hMgdl,
    DateTime? backNearBaselineAt,
    this.verdict,
    this.otherMealInWindow = false,
  }) : mealTime = mealTime.toUtc(),
       peakAt = peakAt?.toUtc(),
       backNearBaselineAt = backNearBaselineAt?.toUtc();

  /// Describes [meal] from [series] as of [now].
  ///
  /// The level before the meal is the median of the readings in the
  /// [InsightThresholds.mealBaselineLookback] up to the meal. While the
  /// window is running the response is pending and carries the peak so
  /// far. Once it is over the response is complete, or has insufficient
  /// data when under [InsightThresholds.mealMinCoverage] of the window has
  /// readings. [otherMeals] only sets [otherMealInWindow].
  factory MealResponse.of(
    MealEntry meal,
    GlucoseSeries series, {
    required DateTime now,
    TargetRange range = TargetRange.standard,
    Iterable<MealEntry> otherMeals = const [],
  }) {
    final window = windowOf(meal.time);
    final shared = otherMeals.any(
      (m) =>
          m.id != meal.id &&
          m.time.isAfter(meal.time) &&
          m.time.isBefore(window.end),
    );
    MealResponse result(
      MealResponseStatus status, {
      double? baseline,
      double? peak,
      DateTime? peakAt,
      double? at2h,
      DateTime? back,
      MealVerdict? verdict,
    }) => MealResponse(
      mealId: meal.id,
      mealTime: meal.time,
      status: status,
      baselineMgdl: baseline,
      peakMgdl: peak,
      peakAt: peakAt,
      valueAt2hMgdl: at2h,
      backNearBaselineAt: back,
      verdict: verdict,
      otherMealInWindow: shared,
    );

    final before = series
        .window(
          meal.time.subtract(InsightThresholds.mealBaselineLookback),
          meal.time.add(const Duration(milliseconds: 1)),
        )
        .readings;
    if (before.length < InsightThresholds.mealBaselineMinReadings) {
      return result(MealResponseStatus.insufficientData);
    }
    final baseline = _median([for (final r in before) r.mgdl]);

    final over = !now.isBefore(window.end);
    final seen = series
        .window(
          window.start,
          over ? window.end : now.add(const Duration(milliseconds: 1)),
        )
        .readings;
    if (over &&
        (seen.isEmpty ||
            GlucoseStats.of(series, window).coverage <
                InsightThresholds.mealMinCoverage)) {
      return result(MealResponseStatus.insufficientData, baseline: baseline);
    }
    if (seen.isEmpty) {
      return result(MealResponseStatus.pending, baseline: baseline);
    }

    var peak = seen.first;
    for (final r in seen) {
      if (r.mgdl > peak.mgdl) peak = r;
    }
    DateTime? back;
    for (final r in seen) {
      if (r.time.isAfter(peak.time) &&
          r.mgdl <= baseline + InsightThresholds.mealNearBaselineMgdl) {
        back = r.time;
        break;
      }
    }
    final checkpoint = meal.time.add(InsightThresholds.mealCheckpoint);
    final at2h = now.isBefore(checkpoint)
        ? null
        : series
              .nearest(
                checkpoint,
                tolerance: InsightThresholds.mealCheckpointTolerance,
              )
              ?.mgdl;
    final rise = peak.mgdl > baseline ? peak.mgdl - baseline : 0.0;
    return result(
      over ? MealResponseStatus.complete : MealResponseStatus.pending,
      baseline: baseline,
      peak: peak.mgdl,
      peakAt: peak.time,
      at2h: at2h,
      back: back,
      verdict: over ? verdictFor(rise, peak.mgdl, range) : null,
    );
  }

  factory MealResponse.fromJson(Map<String, Object?> json) => MealResponse(
    mealId: json['meal']! as String,
    mealTime: timeFromJson(json['time']),
    status: MealResponseStatus.values.byName(json['status']! as String),
    baselineMgdl: doubleFromJson(json['baseline']),
    peakMgdl: doubleFromJson(json['peak']),
    peakAt: json['peakAt'] == null ? null : timeFromJson(json['peakAt']),
    valueAt2hMgdl: doubleFromJson(json['at2h']),
    backNearBaselineAt: json['back'] == null
        ? null
        : timeFromJson(json['back']),
    verdict: json['verdict'] == null
        ? null
        : MealVerdict.values.byName(json['verdict']! as String),
    otherMealInWindow: (json['shared'] as bool?) ?? false,
  );

  /// The window a meal at [mealTime] is described over.
  static TimeRange windowOf(DateTime mealTime) =>
      TimeRange(mealTime, mealTime.add(InsightThresholds.mealWindow));

  /// The verdict for a rise of [riseMgdl] that peaked at [peakMgdl].
  static MealVerdict verdictFor(
    double riseMgdl,
    double peakMgdl,
    TargetRange range,
  ) {
    if (riseMgdl < InsightThresholds.steadyBelowMgdl) return MealVerdict.steady;
    if (riseMgdl > InsightThresholds.spikeAboveMgdl || peakMgdl > range.high) {
      return MealVerdict.spike;
    }
    return MealVerdict.smallBump;
  }

  static double _median(List<double> values) {
    values.sort();
    final mid = values.length ~/ 2;
    return values.length.isOdd
        ? values[mid]
        : (values[mid - 1] + values[mid]) / 2;
  }

  final String mealId;
  final DateTime mealTime;
  final MealResponseStatus status;

  /// The level before the meal. Null when there were too few readings.
  final double? baselineMgdl;

  /// The highest reading in the window (so far, while pending).
  final double? peakMgdl;
  final DateTime? peakAt;

  /// The reading closest to two hours after the meal, if there is one.
  final double? valueAt2hMgdl;

  /// The first reading after the peak that is back within
  /// [InsightThresholds.mealNearBaselineMgdl] of the level before the
  /// meal. Null when that did not happen inside the window.
  final DateTime? backNearBaselineAt;

  /// Null unless [status] is complete.
  final MealVerdict? verdict;

  /// Whether another meal was logged inside this meal's window, so the
  /// curve reflects both.
  final bool otherMealInWindow;

  TimeRange get window => windowOf(mealTime);
  bool get isComplete => status == MealResponseStatus.complete;
  bool get isPending => status == MealResponseStatus.pending;

  /// Peak minus the level before the meal, never negative.
  double? get riseMgdl {
    final b = baselineMgdl, p = peakMgdl;
    if (b == null || p == null) return null;
    return p > b ? p - b : 0;
  }

  Duration? get timeToPeak => peakAt?.difference(mealTime);

  Map<String, Object?> toJson() => {
    'meal': mealId,
    'time': mealTime.millisecondsSinceEpoch,
    'status': status.name,
    'baseline': baselineMgdl,
    'peak': peakMgdl,
    'peakAt': peakAt?.millisecondsSinceEpoch,
    'at2h': valueAt2hMgdl,
    'back': backNearBaselineAt?.millisecondsSinceEpoch,
    'verdict': verdict?.name,
    'shared': otherMealInWindow,
  };

  @override
  bool operator ==(Object other) =>
      other is MealResponse &&
      other.mealId == mealId &&
      other.mealTime == mealTime &&
      other.status == status &&
      other.baselineMgdl == baselineMgdl &&
      other.peakMgdl == peakMgdl &&
      other.peakAt == peakAt &&
      other.valueAt2hMgdl == valueAt2hMgdl &&
      other.backNearBaselineAt == backNearBaselineAt &&
      other.verdict == verdict &&
      other.otherMealInWindow == otherMealInWindow;

  @override
  int get hashCode => Object.hash(
    mealId,
    mealTime,
    status,
    baselineMgdl,
    peakMgdl,
    peakAt,
    valueAt2hMgdl,
    backNearBaselineAt,
    verdict,
    otherMealInWindow,
  );

  @override
  String toString() =>
      'MealResponse($mealId, ${status.name}, $baselineMgdl -> $peakMgdl, '
      '${verdict?.name})';
}

/// The response to each of [meals], oldest meal first.
List<MealResponse> mealResponses(
  Iterable<MealEntry> meals,
  GlucoseSeries series, {
  required DateTime now,
  TargetRange range = TargetRange.standard,
}) {
  final sorted = meals.toList()..sort((a, b) => a.time.compareTo(b.time));
  return [
    for (final m in sorted)
      MealResponse.of(m, series, now: now, range: range, otherMeals: sorted),
  ];
}
