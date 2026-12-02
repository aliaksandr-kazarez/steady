/// Every sentence of analysis the app can say, as templates with
/// `{placeholders}`. This is the only place such text is written.
///
/// Rules: describe what the data did, with the
/// number and the time. No instructions, no judgements, no conditions, no
/// advice. `test/copy/wording_test.dart` scans [all] and fails the build
/// on a word from `forbiddenWording`.
abstract final class Templates {
  // Meal views.
  static const verdictSteady = 'Steady';
  static const verdictSmallBump = 'Small bump';
  static const verdictSpike = 'Spike';
  static const mealPendingLabel = 'In progress';
  static const mealNoDataLabel = 'Not enough data';
  static const mealPending =
      'Readings for this meal are still coming in. The view completes at '
      '{time}.';
  static const mealPendingSoFar =
      'Highest so far: {peak} at {peakTime}. The view completes at {time}.';
  static const mealNoData =
      'There were not enough sensor readings around {time} to describe this '
      'meal.';
  static const mealSteady =
      'After {title} at {time} glucose stayed within {rise} of {baseline}.';
  static const mealRose =
      'After {title} at {time} you rose {rise}, from {baseline} to {peak} at '
      '{peakTime}.';
  static const mealBack = 'You were back near {baseline} by {backTime}.';
  static const mealNotBack =
      'Glucose was not back near {baseline} within {window}.';
  static const mealAt2h = '{checkpoint} after the meal: {value}.';
  static const mealShared =
      'Another meal was logged within {window}, so this curve reflects both.';

  // Unlogged rise prompt.
  static const unloggedRise =
      'Glucose rose {rise} between {start} and {peakTime}. Was there a meal?';
  static const unloggedRiseAction = 'Tag a meal';

  // Day score.
  static const scoreTitle = 'Day score';
  static const scoreTimeInRange = 'Time in range';
  static const scoreSteadiness = 'Steadiness';
  static const scoreMeals = 'Meals at or under {high} after {checkpoint}';
  static const scoreMealsValue = '{under} of {counted}';
  static const scorePoints = '{points} of {max}';
  static const scoreInfo =
      'The day score runs from 0 to 100. It adds up three things about the '
      'day: time in range ({tirWeight} of the score), steadiness, which is '
      'how little glucose moved around ({steadyWeight}), and the share of '
      'logged meals at or under {high} {checkpoint} later ({mealWeight}). '
      'On a day without logged meals the first two make up the whole '
      'score. It is a summary of these numbers and nothing else.';
  static const scoreNone =
      'A day score appears once there are {covered} of sensor readings.';

  // Patterns.
  static const weekTitle = 'Last 7 days and the 7 before';
  static const weekBody =
      'Time in range was {thisTir} over the last 7 days and {lastTir} over '
      'the 7 days before. Average glucose was {thisMean} and {lastMean}.';
  static const dayPartTitle = 'Time of day';
  static const dayPartBody =
      'Over the last {days} days, time in range was lowest between {from} '
      'and {to}: {share}, against {overall} across the whole day.';
  static const dayPartAbove = 'Above range in those hours: {above}.';
  static const dayPartBelow = 'Below range in those hours: {below}.';
  static const sameMealTitle = '{title}, {count} times';
  static const sameMealBody =
      'The rise after {title} ranged from {span} and was {mean} on average. '
      'The average peak was {peak}.';
  static const activityTitle = 'Meals and activity';
  static const activityBody =
      'After the {activeCount} followed by activity within {within}, the '
      'average rise was {activeRise}. After the {restCount} without, it was '
      '{restRise}.';

  // Weekly summary rows.
  static const rowTimeInRange = 'Time in range ({low} to {high})';
  static const rowAbove = 'Above range';
  static const rowBelow = 'Below range';
  static const rowAverage = 'Average glucose';
  static const rowGmi = 'GMI';
  static const gmiNote = 'An estimate from sensor data, not a lab test.';
  static const rowVariability = 'Variability (CV)';
  static const rowCoverage = 'Time with sensor data';
  static const rowLows = 'Times below {low} for {minutes} min or longer';
  static const rowMeals = 'Meals logged';
  static const mealsBreakdown =
      '{steady} steady, {bumps} small bump, {spikes} spike';
  static const rowScore = 'Average day score';
  static const previousWeek = '{value} the week before';
  static const earlyEstimate =
      'Early estimate: based on less than {days} days with sensor data for '
      '{coverage} of the time.';
  static const noValue = 'No data';

  // Insights screen.
  static const insightsPeriod = 'Period';
  static const insightsRange = 'in range {low} to {high}';
  static const insightsTirSemantics = '{share} in range, {low} to {high}';
  static const legendVeryLow = 'Very low {share}';
  static const legendLow = 'Low {share}';
  static const legendHigh = 'High {share}';
  static const legendVeryHigh = 'Very high {share}';
  static const tileAverage = 'Average';
  static const tileGmi = 'GMI';
  static const tileVariability = 'Variability';
  static const tileWear = 'Sensor data';
  static const tileHint = 'What is this?';
  static const sectionTypicalDay = 'Your typical day';
  static const typicalDaySemantics =
      'Typical day over the last {days} days: median glucose with the '
      'middle 50 and 90 percent of readings, against the range {low} to '
      '{high}.';
  static const typicalDayNone =
      'The typical day appears once there are readings across the day.';
  static const sectionOvernight = 'Overnight';
  static const overnightBody =
      'From {from} to {to}, over {nights}: time in range {tir}, average '
      'glucose {mean}.';
  static const overnightLows =
      'Nights with time below {low} for {minutes} min or longer: {count}.';
  static const sleepBody =
      'Sleep data for {nights}, {asleep} asleep on average. While asleep: '
      'time in range {tir}, average glucose {mean}.';
  static const overnightNone =
      'Overnight figures appear once there are nights with sensor data.';
  static const sectionPatterns = 'Patterns';
  static const patternsNone =
      'No patterns yet. They appear when there are enough days or meals to '
      'compare.';
  static const insightsBasis =
      'Based on sensor data from the last {days} days.';
  static const insightsNoData = 'No sensor readings in the last {days} days.';
  static const weeklyLink = 'Weekly summary';
  static const weeklyLinkBody =
      'One page with the numbers of a week, to share as a PDF.';

  // "What is this?" sheets for the Insights numbers.
  static const infoDone = 'Done';
  static const infoTirTitle = 'Time in range';
  static const infoTir =
      'The share of time with sensor readings from {low} to {high}. The bar '
      'also shows time below {low}, with under {veryLow} as very low, and '
      'time above {high}, with over {veryHigh} as very high. Each reading '
      'stands for the time until the next one, up to {cap}.';
  static const infoAverageTitle = 'Average glucose';
  static const infoAverage =
      'The average of your sensor readings over the period, weighted by '
      'the time each reading stands for.';
  static const infoGmiTitle = 'GMI';
  static const infoGmi =
      'Glucose management indicator: {intercept} + {slope} x average '
      'glucose in mg/dL (Bergenstal et al. 2018). It is an '
      'estimate from sensor data, not a lab test, and the two can differ.';
  static const infoVariabilityTitle = 'Variability (CV)';
  static const infoVariability =
      'The coefficient of variation: the standard deviation of your '
      'readings divided by their average, as a percentage. It describes '
      'how far readings moved around the average.';
  static const infoWearTitle = 'Sensor data';
  static const infoWear =
      'The share of the period with sensor data. A gap of more than {cap} '
      'between readings counts as no data.';

  // Weekly summary page and PDF.
  static const weeklyTitle = 'Weekly summary';
  static const weeklyThisWeek = 'This week';
  static const weeklyLastWeek = 'Last week';
  static const weeklyWeekOf = 'Week of {date}';
  static const weeklyDates = '{start} to {end}';
  static const weeklySoFar = 'So far, up to {time} today.';
  static const weeklyUnits = 'Glucose in {unit}.';
  static const weeklyNumbers = 'The week in numbers';
  static const weeklyPatterns = 'Patterns';
  static const weeklyMethodology = 'How the numbers are worked out';
  static const weeklyPrevious = 'Previous week';
  static const weeklyNext = 'Next week';
  static const weeklyShare = 'Share PDF';
  static const weeklyShareFailed = 'The PDF could not be shared.';
  static const weeklyPdfTitle = 'Steady weekly summary';
  static const weeklyCreated = 'Created on {date}.';

  // Footer shown with every insight and summary.
  static const footer =
      'Steady describes your sensor data. It is not medical advice. Talk '
      'with your care team about decisions.';

  // Methodology page. Numbers are filled in from the thresholds in
  // steady_core, so this text cannot drift from the code.
  static const methodBandsTitle = 'Time in range';
  static const methodBands =
      'Each reading stands for the time until the next one, up to {cap}. '
      'Longer stretches count as no data. Time in range is the share of that '
      'time from {low} to {high}. Below range is under {low}, with under '
      '{veryLow} shown separately. Above range is over {high}, with over '
      '{veryHigh} shown separately. The limits follow the international '
      'consensus on CGM metrics (Battelino et al. 2019). All '
      'four limits can be changed in Settings, by preset or one by one.';
  static const methodAverageTitle = 'Average, GMI and variability';
  static const methodAverage =
      'Average glucose is weighted by time. GMI (%) = {intercept} + {slope} '
      'x average glucose in mg/dL (Bergenstal et al. 2018). '
      'It is an estimate from sensor data, not a lab test. Variability (CV) '
      'is the standard deviation divided by the average. A figure is '
      'labelled an early estimate until it covers {days} days with sensor '
      'data for {coverage} of the time.';
  static const methodEventsTitle = 'Rises, lows and nights';
  static const methodEvents =
      'A rise is an increase of at least {rise} over the lowest reading of '
      'the {lookback} before. A low is time under {low} lasting {lowMin} or '
      'longer. The night runs from {nightStart} to {nightEnd}. A rise with '
      'no meal logged from {mealLookback} before it started up to its peak '
      'gets a prompt to tag one; rises that start during the night do not.';
  static const methodMealsTitle = 'Meal views';
  static const methodMeals =
      'The starting level is the median of the readings in the {lookback} '
      'before the meal. The view covers the {window} after it and needs '
      'sensor data for {coverage} of that time. The rise is the highest '
      'reading minus the starting level. "Back near" means within {near} of '
      'the starting level, after the peak. Steady: a rise under {steady}. '
      'Spike: a rise over {spike}, or a rise of {steady} or more that peaks '
      'above {high}. Small bump: everything between.';
  static const methodScoreTitle = 'Day score';
  static const methodScore =
      'The day score runs from 0 to 100 and is the sum of three parts: time '
      'in range ({tirWeight} of the score), steadiness ({steadyWeight}), '
      'which is 1 minus CV divided by {cvCeiling}, kept between 0 and 1, '
      'and the share of logged meals at or under {high} {checkpoint} later '
      '({mealWeight}). On a day without logged meals the first two parts '
      'make up the whole score in the same proportion. The score is a '
      'summary of these three numbers and nothing else; a day needs '
      '{covered} of sensor readings to get one.';
  static const methodPatternsTitle = 'Patterns';
  static const methodPatterns =
      'Patterns compare groups of your own days or meals and are shown only '
      'when each group has at least {min} entries. A day counts when it has '
      'sensor data for {coverage} of it. Weeks are compared over {week} days '
      'each. Time of day uses {partHours}-hour parts from midnight and is '
      'shown when one part is at least {gap} points under the whole day. '
      'Meals are matched by title. A meal counts as followed by activity '
      'when, within {within} of it, there was a logged activity or workout '
      'of {activityMin} or longer, or {steps} steps. Patterns describe what '
      'happened; they do not show what caused it.';

  /// Every template above, for the wording scan.
  static const all = <String>[
    verdictSteady,
    verdictSmallBump,
    verdictSpike,
    mealPendingLabel,
    mealNoDataLabel,
    mealPending,
    mealPendingSoFar,
    mealNoData,
    mealSteady,
    mealRose,
    mealBack,
    mealNotBack,
    mealAt2h,
    mealShared,
    unloggedRise,
    unloggedRiseAction,
    scoreTitle,
    scoreTimeInRange,
    scoreSteadiness,
    scoreMeals,
    scoreMealsValue,
    scorePoints,
    scoreInfo,
    scoreNone,
    weekTitle,
    weekBody,
    dayPartTitle,
    dayPartBody,
    dayPartAbove,
    dayPartBelow,
    sameMealTitle,
    sameMealBody,
    activityTitle,
    activityBody,
    rowTimeInRange,
    rowAbove,
    rowBelow,
    rowAverage,
    rowGmi,
    gmiNote,
    rowVariability,
    rowCoverage,
    rowLows,
    rowMeals,
    mealsBreakdown,
    rowScore,
    previousWeek,
    earlyEstimate,
    noValue,
    footer,
    methodBandsTitle,
    methodBands,
    methodAverageTitle,
    methodAverage,
    methodEventsTitle,
    methodEvents,
    methodMealsTitle,
    methodMeals,
    methodScoreTitle,
    methodScore,
    methodPatternsTitle,
    methodPatterns,
    insightsPeriod,
    insightsRange,
    insightsTirSemantics,
    legendVeryLow,
    legendLow,
    legendHigh,
    legendVeryHigh,
    tileAverage,
    tileGmi,
    tileVariability,
    tileWear,
    tileHint,
    sectionTypicalDay,
    typicalDaySemantics,
    typicalDayNone,
    sectionOvernight,
    overnightBody,
    overnightLows,
    sleepBody,
    overnightNone,
    sectionPatterns,
    patternsNone,
    insightsBasis,
    insightsNoData,
    weeklyLink,
    weeklyLinkBody,
    infoDone,
    infoTirTitle,
    infoTir,
    infoAverageTitle,
    infoAverage,
    infoGmiTitle,
    infoGmi,
    infoVariabilityTitle,
    infoVariability,
    infoWearTitle,
    infoWear,
    weeklyTitle,
    weeklyThisWeek,
    weeklyLastWeek,
    weeklyWeekOf,
    weeklyDates,
    weeklySoFar,
    weeklyUnits,
    weeklyNumbers,
    weeklyPatterns,
    weeklyMethodology,
    weeklyPrevious,
    weeklyNext,
    weeklyShare,
    weeklyShareFailed,
    weeklyPdfTitle,
    weeklyCreated,
  ];
}

final _placeholder = RegExp(r'\{(\w+)\}');

/// Fills the `{placeholders}` of [template] from [values]. Throws when a
/// placeholder has no value or a value has no placeholder, so a template
/// and its caller cannot drift apart unnoticed.
String fill(String template, [Map<String, String> values = const {}]) {
  final used = <String>{};
  final out = template.replaceAllMapped(_placeholder, (m) {
    final key = m[1]!;
    final value = values[key];
    if (value == null) {
      throw ArgumentError('No value for {$key} in "$template"');
    }
    used.add(key);
    return value;
  });
  final unused = values.keys.where((k) => !used.contains(k));
  if (unused.isNotEmpty) {
    throw ArgumentError('Unused values $unused for "$template"');
  }
  return out;
}
