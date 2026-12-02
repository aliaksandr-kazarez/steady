/// Direction and speed of glucose change, matching the five CGM arrows.
///
/// A reading whose source reports no trend carries `null` instead.
enum Trend {
  fallingFast,
  falling,
  flat,
  rising,
  risingFast;

  /// Maps a rate of change in mg/dL per minute to a trend, using the common
  /// CGM thresholds of 1 and 2 mg/dL per minute. Returns null for NaN.
  static Trend? fromRate(double mgdlPerMinute) {
    if (mgdlPerMinute.isNaN) return null;
    if (mgdlPerMinute <= -2) return Trend.fallingFast;
    if (mgdlPerMinute <= -1) return Trend.falling;
    if (mgdlPerMinute < 1) return Trend.flat;
    if (mgdlPerMinute < 2) return Trend.rising;
    return Trend.risingFast;
  }
}
