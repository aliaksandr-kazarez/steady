import 'package:steady_core/steady_core.dart';

/// Which read to offer when. A pure function of its inputs, so the same
/// day always gives the same answer and tests need no randomness.
abstract final class SnackPicker {
  /// The read to offer in one place right now, with the trigger that
  /// picked it (null for the fallback), or null when there is none left.
  ///
  /// [triggers] are what the data shows, most pressing first; the first
  /// one that still has a read wins. Reads opened before today are never
  /// offered again. A read opened today stays the pick for the rest of the
  /// day, so the place it was offered in shows it as read instead of
  /// swapping in another. With [fallback], a day with no matching read
  /// gets the next unread one, so the whole set is met over time.
  static ({Snack snack, String? trigger})? forMoment(
    List<Snack> snacks,
    List<String> triggers,
    DateTime now, {
    Map<String, DateTime> readAt = const {},
    bool fallback = true,
  }) {
    final local = now.toLocal();
    final midnight = DateTime(local.year, local.month, local.day);
    final pool = [
      for (final s in snacks)
        if (readAt[s.id]?.isBefore(midnight) != true) s,
    ]..sort((a, b) => a.id.compareTo(b.id));
    if (pool.isEmpty) return null;
    final dayNumber = DateTime.utc(
      local.year,
      local.month,
      local.day,
    ).difference(DateTime.utc(2020)).inDays;
    for (final t in triggers) {
      final fits = [
        for (final s in pool)
          if (s.triggers.contains(t)) s,
      ];
      if (fits.isNotEmpty) {
        return (snack: fits[dayNumber % fits.length], trigger: t);
      }
    }
    if (!fallback) return null;
    return (snack: pool[dayNumber % pool.length], trigger: null);
  }
}
