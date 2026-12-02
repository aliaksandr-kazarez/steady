import 'package:meta/meta.dart';

/// Glucose band relative to the international consensus CGM ranges
/// (Battelino et al., Diabetes Care 2019).
enum GlucoseBand { veryLow, low, inRange, high, veryHigh }

/// One of the four limits of a [TargetRange].
enum RangeEdge {
  veryHigh([200, 220, 240, 250, 260, 280, 300]),
  high([120, 130, 140, 150, 160, 170, 180, 190, 200, 210, 220]),
  low([60, 65, 70, 75, 80, 85, 90, 95, 100]),
  veryLow([40, 45, 50, 54, 55, 60]);

  const RangeEdge(this.choices);

  /// The values a person can pick for this limit, in mg/dL, lowest first.
  /// They keep the range within the bounds CGM reports use; a value is
  /// only allowed when the four limits stay in order.
  final List<double> choices;
}

/// Band limits in mg/dL.
@immutable
final class TargetRange {
  const TargetRange({
    this.veryLow = 54,
    this.low = 70,
    this.high = 180,
    this.veryHigh = 250,
  }) : assert(veryLow < low && low < high && high < veryHigh);

  /// The consensus range for most adults with type 1 or type 2 diabetes.
  static const standard = TargetRange();

  /// Null unless the limits are in order and each is one of its
  /// [RangeEdge.choices] (so a stored or hand-made range stays sane).
  static TargetRange? tryCreate({
    required double veryLow,
    required double low,
    required double high,
    required double veryHigh,
  }) {
    if (!(veryLow < low && low < high && high < veryHigh)) return null;
    if (!RangeEdge.veryLow.choices.contains(veryLow) ||
        !RangeEdge.low.choices.contains(low) ||
        !RangeEdge.high.choices.contains(high) ||
        !RangeEdge.veryHigh.choices.contains(veryHigh)) {
      return null;
    }
    return TargetRange(
      veryLow: veryLow,
      low: low,
      high: high,
      veryHigh: veryHigh,
    );
  }

  final double veryLow;
  final double low;
  final double high;
  final double veryHigh;

  double edge(RangeEdge e) => switch (e) {
    RangeEdge.veryLow => veryLow,
    RangeEdge.low => low,
    RangeEdge.high => high,
    RangeEdge.veryHigh => veryHigh,
  };

  /// The range with [e] moved to the next allowed choice up ([up] true) or
  /// down, skipping choices that would put the limits out of order. Null
  /// when there is no such choice.
  TargetRange? step(RangeEdge e, {required bool up}) {
    final all = up ? e.choices : e.choices.reversed.toList();
    final current = edge(e);
    for (final v in all) {
      if (up ? v <= current : v >= current) continue;
      final next = _with(e, v);
      if (next != null) return next;
    }
    return null;
  }

  TargetRange? _with(RangeEdge e, double v) => tryCreate(
    veryLow: e == RangeEdge.veryLow ? v : veryLow,
    low: e == RangeEdge.low ? v : low,
    high: e == RangeEdge.high ? v : high,
    veryHigh: e == RangeEdge.veryHigh ? v : veryHigh,
  );

  /// Below 54 very low, 54 to 69 low, 70 to 180 in range, 181 to 250 high,
  /// above 250 very high (with the standard limits).
  GlucoseBand classify(double mgdl) {
    if (mgdl < veryLow) return GlucoseBand.veryLow;
    if (mgdl < low) return GlucoseBand.low;
    if (mgdl <= high) return GlucoseBand.inRange;
    if (mgdl <= veryHigh) return GlucoseBand.high;
    return GlucoseBand.veryHigh;
  }

  TargetRange copyWith({
    double? veryLow,
    double? low,
    double? high,
    double? veryHigh,
  }) => TargetRange(
    veryLow: veryLow ?? this.veryLow,
    low: low ?? this.low,
    high: high ?? this.high,
    veryHigh: veryHigh ?? this.veryHigh,
  );

  @override
  bool operator ==(Object other) =>
      other is TargetRange &&
      other.veryLow == veryLow &&
      other.low == low &&
      other.high == high &&
      other.veryHigh == veryHigh;

  @override
  int get hashCode => Object.hash(veryLow, low, high, veryHigh);

  @override
  String toString() => 'TargetRange($veryLow, $low, $high, $veryHigh)';
}

/// Published share-of-time goals that come with a range, as fractions.
/// A null field has no published goal for that preset.
@immutable
final class RangeGoals {
  const RangeGoals({
    required this.inRangeOver,
    this.belowUnder,
    this.veryLowUnder,
    this.aboveUnder,
    this.veryHighUnder,
  });

  /// Time in range should be more than this.
  final double inRangeOver;

  /// Time under the low limit (very low included) should be less than this.
  final double? belowUnder;

  /// Time under the very low limit should be less than this.
  final double? veryLowUnder;

  /// Time over the high limit (very high included) should be less than this.
  final double? aboveUnder;

  /// Time over the very high limit should be less than this.
  final double? veryHighUnder;
}

/// Ranges published by trusted sources, plus the person's own.
enum RangePreset {
  /// International consensus for most adults with type 1 or type 2
  /// diabetes (Battelino et al., Diabetes Care 2019; ADA Standards of
  /// Care, section 6).
  standard(
    TargetRange.standard,
    RangeGoals(
      inRangeOver: 0.70,
      belowUnder: 0.04,
      veryLowUnder: 0.01,
      aboveUnder: 0.25,
      veryHighUnder: 0.05,
    ),
  ),

  /// The same consensus, for older adults or people at higher risk of
  /// lows: the same limits with goals that ask for fewer lows.
  olderOrHighRisk(
    TargetRange.standard,
    RangeGoals(inRangeOver: 0.50, belowUnder: 0.01, veryHighUnder: 0.10),
  ),

  /// 70 to 140, the span where adults without diabetes spent about 96% of
  /// the day (Shah et al., J Clin Endocrinol Metab 2019). A reference,
  /// not a treatment target, so it has no goals.
  tight(TargetRange(low: 70, high: 140), null),

  /// Limits the person set.
  custom(null, null);

  const RangePreset(this.range, this.goals);

  /// The preset's limits; null for [custom].
  final TargetRange? range;

  /// The published goals that go with it, if any.
  final RangeGoals? goals;
}
