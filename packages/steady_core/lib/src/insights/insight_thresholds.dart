/// Every threshold the meal views, the day score and the patterns use, in
/// one place, so the in-app methodology page can list them and a change is
/// a one-line diff. Thresholds of the basic metrics are in
/// `MetricThresholds`.
abstract final class InsightThresholds {
  /// The level before a meal is the median of the readings in the
  /// [mealBaselineLookback] before it; fewer than
  /// [mealBaselineMinReadings] gives no meal view.
  static const mealBaselineLookback = Duration(minutes: 30);
  static const mealBaselineMinReadings = 2;

  /// A meal view covers [mealWindow] after the meal and is pending until
  /// the window is over. It needs sensor data for [mealMinCoverage] of it.
  static const mealWindow = Duration(hours: 3);
  static const mealMinCoverage = 0.70;

  /// The value "at 2 h" is the reading closest to [mealCheckpoint] after
  /// the meal, within [mealCheckpointTolerance].
  static const mealCheckpoint = Duration(hours: 2);
  static const mealCheckpointTolerance = Duration(minutes: 10);

  /// "Back near the starting level" is within this of the level before
  /// the meal, after the peak.
  static const mealNearBaselineMgdl = 10.0;

  /// A rise under [steadyBelowMgdl] is steady. A rise over
  /// [spikeAboveMgdl], or a rise of at least [steadyBelowMgdl] that peaks
  /// above the high limit of the target range, is a spike. Anything else
  /// is a small bump.
  static const steadyBelowMgdl = 30.0;
  static const spikeAboveMgdl = 60.0;

  /// A rise is unlogged when no meal was logged from
  /// [unloggedMealLookback] before it started up to its peak.
  static const unloggedMealLookback = Duration(minutes: 45);

  /// Day score weights. They sum to 1. Without logged meals the meal
  /// weight is shared out over the other two in proportion.
  static const scoreTimeInRangeWeight = 0.60;
  static const scoreSteadinessWeight = 0.25;
  static const scoreMealsWeight = 0.15;

  /// Steadiness is 1 - CV / [scoreCvCeiling], kept between 0 and 1.
  static const scoreCvCeiling = 50.0;

  /// A day needs at least this much sensor data to get a score.
  static const scoreMinCovered = Duration(hours: 2);

  /// A comparison needs at least this many samples (days or meals) on
  /// each side. Below it nothing is said.
  static const minSamples = 3;

  /// A day, or a part of a day, counts as a sample when it has sensor data
  /// for at least this share of it.
  static const sampleMinCoverage = 0.70;

  /// Weeks are compared over this many days each.
  static const weekDays = 7;

  /// Patterns look at this many days by default.
  static const patternDays = 14;

  /// The day is split into parts of this many hours, from midnight.
  static const dayPartHours = 6;

  /// A part of the day is only called out when its time in range is at
  /// least this far (as a fraction of 1) under the figure for all parts.
  static const dayPartMinGap = 0.05;

  /// A meal was followed by activity when, within [activityAfterMeal] of
  /// it, there was a logged activity or a recorded workout of at least
  /// [activityMinDuration], or at least [activityMinSteps] steps.
  static const activityAfterMeal = Duration(minutes: 90);
  static const activityMinDuration = Duration(minutes: 10);
  static const activityMinSteps = 1000;

  /// At most this many "same meal" patterns are returned.
  static const sameMealMax = 3;
}
