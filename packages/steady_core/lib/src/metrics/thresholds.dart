/// Every threshold the metrics and events use, in one place, so the in-app
/// methodology page can list them and a change is a one-line diff.
///
/// Values follow the international consensus on CGM metrics (Battelino et
/// al., Diabetes Care 2019) and the GMI formula (Bergenstal et al.,
/// Diabetes Care 2018). Band limits themselves live in `TargetRange`.
abstract final class MetricThresholds {
  /// The most time one reading may stand for. A reading weighs the time to
  /// the next reading up to this cap; anything longer counts as no data.
  static const maxSampleWeight = Duration(minutes: 15);

  /// GMI (%) = [gmiIntercept] + [gmiSlope] x mean glucose in mg/dL.
  static const gmiIntercept = 3.31;
  static const gmiSlope = 0.02392;

  /// A period summary is an early estimate unless it spans at least
  /// [sufficientPeriod] with sensor data for at least [sufficientCoverage]
  /// of it.
  static const sufficientPeriod = Duration(days: 14);
  static const sufficientCoverage = 0.70;

  /// AGP: width of a time-of-day bin, and the percentiles reported.
  static const agpBinWidth = Duration(minutes: 15);
  static const agpPercentiles = [5, 25, 50, 75, 95];

  /// AGP: the usual number of days folded together.
  static const agpPeriod = Duration(days: 14);

  /// A low is time under the target range's low limit lasting at least
  /// this long without a break in the data.
  static const lowMinDuration = Duration(minutes: 15);

  /// A rise is at least [riseMinMgdl] above the lowest value of the
  /// preceding [riseLookback]. It ends once glucose comes back down by
  /// [riseRecoveryShare] of the rise, after [risePlateau] without a new
  /// peak, or at a gap over [eventMaxGap].
  static const riseMinMgdl = 30.0;
  static const riseLookback = Duration(minutes: 90);
  static const riseRecoveryShare = 0.5;
  static const risePlateau = Duration(minutes: 60);
  static const eventMaxGap = Duration(minutes: 20);

  /// The night is local [nightStartHour]:00 to [nightEndHour]:00. The dawn
  /// change is the value at the end of the night minus the lowest value
  /// from [dawnFromHour]:00; the end value is the last reading within
  /// [dawnEndTolerance] before the end.
  static const nightStartHour = 0;
  static const nightEndHour = 6;
  static const dawnFromHour = 3;
  static const dawnEndTolerance = Duration(minutes: 15);
}
