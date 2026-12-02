import 'package:steady_core/steady_core.dart';

/// What the person is logging.
enum LogKind { meal, activity, note }

/// How big a meal was, as the person sees it. Stored as a meal tag.
enum Portion { small, regular, large }

/// When in the day a meal usually happens, from its wall-clock hour.
enum MealSlot { breakfast, lunch, dinner, snack }

MealSlot mealSlotAt(int hour) {
  if (hour >= 4 && hour < 11) return MealSlot.breakfast;
  if (hour >= 11 && hour < 16) return MealSlot.lunch;
  if (hour >= 17 && hour < 22) return MealSlot.dinner;
  return MealSlot.snack;
}

/// Wording for logging and the log list. Plain and descriptive: it names
/// what was logged and when, never judges a meal or suggests one.
abstract final class LogCopy {
  /// Activities offered in the sheet, in display order.
  static const activityChoices = [
    ActivityKind.walk,
    ActivityKind.run,
    ActivityKind.cycle,
    ActivityKind.swim,
    ActivityKind.strength,
    ActivityKind.yoga,
    ActivityKind.other,
  ];

  /// Quick tags for a note. Tapping one adds the word to the note text.
  static const noteTags = [
    'Sleep',
    'Stress',
    'Illness',
    'Medication',
    'Alcohol',
  ];

  static String kind(LogKind kind) => switch (kind) {
    LogKind.meal => 'Meal',
    LogKind.activity => 'Activity',
    LogKind.note => 'Note',
  };

  static String activity(ActivityKind kind) => switch (kind) {
    ActivityKind.walk => 'Walk',
    ActivityKind.run => 'Run',
    ActivityKind.cycle => 'Cycling',
    ActivityKind.swim => 'Swim',
    ActivityKind.strength => 'Strength',
    ActivityKind.yoga => 'Yoga',
    ActivityKind.other => 'Other activity',
  };

  static String portion(Portion p) => switch (p) {
    Portion.small => 'Small',
    Portion.regular => 'Regular',
    Portion.large => 'Large',
  };

  static String usually(MealSlot slot) => switch (slot) {
    MealSlot.breakfast => 'Usually breakfast',
    MealSlot.lunch => 'Usually lunch',
    MealSlot.dinner => 'Usually dinner',
    MealSlot.snack => 'Usually a snack',
  };

  /// "30 min", "1 h", "1 h 15 min".
  static String minutes(int m) {
    if (m < 60) return '$m min';
    final h = m ~/ 60;
    final r = m % 60;
    return r == 0 ? '$h h' : '$h h $r min';
  }

  /// The time chip in the sheet: "Now, 09:41", "08:10", "Yesterday, 21:30",
  /// "27 Nov, 12:05". [wall] and [today] hold local wall-clock fields.
  static String timeChip(DateTime wall, DateTime today, {bool now = false}) {
    final clock = hhmm(wall);
    if (now) return 'Now, $clock';
    final days = _daysBetween(wall, today);
    if (days == 0) return clock;
    if (days == 1) return 'Yesterday, $clock';
    return '${wall.day} ${_monthsShort[wall.month - 1]}, $clock';
  }

  /// Large title of a day in the log list: "Today", "Yesterday", "Saturday".
  static String dayName(DateTime day, DateTime today) {
    final days = _daysBetween(day, today);
    if (days == 0) return 'Today';
    if (days == 1) return 'Yesterday';
    return _weekdays[day.weekday - 1];
  }

  /// The small line above it: "30 November", or "30 November 2025" in
  /// another year.
  static String dateLine(DateTime day, DateTime today) {
    final base = '${day.day} ${_months[day.month - 1]}';
    return day.year == today.year ? base : '$base ${day.year}';
  }

  static const emptyDayTitle = 'Nothing logged';
  static const emptyToday =
      'Meals, activity and notes you log show up here, next to your glucose.';
  static const emptyPastDay = 'No meals, activity or notes on this day.';

  static String hhmm(DateTime t) => '${_two(t.hour)}:${_two(t.minute)}';

  static int _daysBetween(DateTime a, DateTime b) => DateTime.utc(
    b.year,
    b.month,
    b.day,
  ).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

  static String _two(int v) => v.toString().padLeft(2, '0');

  static const _weekdays = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  static const _months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  static const _monthsShort = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
}

/// Portion tags as stored on a [MealEntry].
abstract final class PortionTag {
  static const _prefix = 'portion:';

  static String of(Portion p) => '$_prefix${p.name}';

  /// The portion in [tags], or regular when none is set.
  static Portion read(List<String> tags) {
    for (final t in tags) {
      if (!t.startsWith(_prefix)) continue;
      final name = t.substring(_prefix.length);
      for (final p in Portion.values) {
        if (p.name == name) return p;
      }
    }
    return Portion.regular;
  }

  /// [tags] with any portion tag replaced by [p].
  static List<String> write(List<String> tags, Portion p) => [
    for (final t in tags)
      if (!t.startsWith(_prefix)) t,
    of(p),
  ];
}
