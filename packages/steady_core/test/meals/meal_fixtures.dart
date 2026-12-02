import 'package:steady_core/steady_core.dart';

import '../metrics/fixtures.dart';

MealEntry meal(String id, num minute, {String title = 'Lunch'}) =>
    MealEntry(id: id, time: at(minute), utcOffset: Duration.zero, title: title);

/// Readings every 5 minutes from 30 minutes before [mealMinute] to 185
/// after: flat at [baseline], straight up to [peak] at [peakAfter] minutes,
/// straight back down to [baseline] at [backAfter], then flat.
List<GlucoseReading> mealCurve(
  num mealMinute, {
  double baseline = 100,
  required double peak,
  int peakAfter = 45,
  int backAfter = 120,
}) => every(5, mealMinute - 30, mealMinute + 186, (m) {
  final t = m - mealMinute;
  if (t <= 0 || t >= backAfter) return baseline;
  if (t <= peakAfter) return baseline + (peak - baseline) * t / peakAfter;
  return peak - (peak - baseline) * (t - peakAfter) / (backAfter - peakAfter);
});

/// A complete response with the given numbers, for tests that only need
/// the result.
MealResponse response(
  String id,
  num minute, {
  double baseline = 100,
  required double rise,
  double? at2h,
  MealVerdict? verdict,
}) => MealResponse(
  mealId: id,
  mealTime: at(minute),
  status: MealResponseStatus.complete,
  baselineMgdl: baseline,
  peakMgdl: baseline + rise,
  peakAt: at(minute + 45),
  valueAt2hMgdl: at2h ?? baseline,
  verdict:
      verdict ??
      MealResponse.verdictFor(rise, baseline + rise, TargetRange.standard),
);
