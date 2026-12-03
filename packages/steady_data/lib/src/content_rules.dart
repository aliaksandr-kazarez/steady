/// The safety and shape rules for Learn reads, the same as
/// `content/rules.json` (which the publishing check reads; a test keeps
/// the two equal). The app applies them to reads it downloads, so text
/// that names a condition or gives advice is never shown even if it were
/// published by mistake.
abstract final class ContentRules {
  static const topics = {
    'appointments',
    'basics',
    'cgm',
    'food',
    'highs',
    'lows',
    'movement',
    'sleep',
    'stress',
  };

  static const triggers = {
    'after_meal_spike',
    'first_week',
    'high_time_in_range',
    'high_variability',
    'low_reading',
    'no_data',
    'overnight_high',
    'overnight_low',
    'post_walk',
    'weekly_summary',
  };

  static const sourceUrl = r'^https://[a-z0-9.-]+\.(gov)/\S*$';

  /// Words that make the app sound like it diagnoses, treats or gives
  /// dosing advice, or that moralise food. Case-insensitive.
  static const forbidden =
      r'\b(cure[sd]?|treat(s|ed|ing|ment|ments)?|diagnos\w*|prescri\w*|'
      r'dos(e|es|ed|ing|age|ages)|miracle|detox\w*|guarantee\w*|bad|'
      r'cheat\w*|junk|clean eating|must|should|never|always)\b';

  /// Condition names: reads never name one. Case-insensitive.
  static const conditions =
      r'\b(diabet\w*|prediabet\w*|type [12]|a1c|hba1c|insulin\w*|'
      r'hypoglyc\w*|hyperglyc\w*|disease\w*|patients?)\b';

  static const bodyWords = (35, 90);
  static const titleMaxChars = 50;
  static const takeawayMaxWords = 20;
  static const snackCount = (30, 40);
}
