import 'package:meta/meta.dart';
import 'package:steady_core/steady_core.dart';

import 'log_copy.dart';

/// A meal the person logged before, offered as a one-tap fill.
@immutable
final class RecentMeal {
  const RecentMeal({required this.title, required this.subtitle});

  final String title;

  /// e.g. "Usually breakfast".
  final String subtitle;

  @override
  bool operator ==(Object other) =>
      other is RecentMeal && other.title == title && other.subtitle == subtitle;

  @override
  int get hashCode => Object.hash(title, subtitle);

  @override
  String toString() => 'RecentMeal($title, $subtitle)';
}

/// The distinct meal titles in [entries], most recently logged first, at
/// most [limit]. Titles match ignoring case and surrounding spaces; the
/// newest spelling wins. Each says when in the day it is usually eaten.
List<RecentMeal> recentMeals(Iterable<LogEntry> entries, {int limit = 4}) {
  final meals = entries.whereType<MealEntry>().toList()
    ..sort((a, b) => b.time.compareTo(a.time));
  final order = <String>[];
  final spelling = <String, String>{};
  final slots = <String, Map<MealSlot, int>>{};
  for (final m in meals) {
    final title = m.title.trim();
    if (title.isEmpty) continue;
    final key = title.toLowerCase();
    if (!spelling.containsKey(key)) {
      order.add(key);
      spelling[key] = title;
    }
    final slot = mealSlotAt(m.wallTime.hour);
    final counts = slots.putIfAbsent(key, () => {});
    counts[slot] = (counts[slot] ?? 0) + 1;
  }
  return [
    for (final key in order.take(limit))
      RecentMeal(
        title: spelling[key]!,
        subtitle: LogCopy.usually(_mostCommon(slots[key]!)),
      ),
  ];
}

MealSlot _mostCommon(Map<MealSlot, int> counts) {
  var best = MealSlot.snack;
  var n = -1;
  // Ties go to the earlier slot of the day, so the order is stable.
  for (final s in MealSlot.values) {
    final c = counts[s] ?? 0;
    if (c > n) {
      best = s;
      n = c;
    }
  }
  return best;
}
