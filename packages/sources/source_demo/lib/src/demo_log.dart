import 'package:steady_core/steady_core.dart';

import 'demo_model.dart';

/// Logged meals that line up with the rises of [model], for the [days]
/// local days up to [now]: what someone using the sample data might have
/// written down. Meals that start after [now] are left out.
///
/// Used only by demo mode, so the sample curve shows meal rises, meal
/// insights and a full week without anyone logging by hand.
List<MealEntry> demoMealLog(DemoModel model, DateTime now, {int days = 14}) {
  const dayMinutes = 1440;
  const minuteMs = 60000;
  final offsetMs = model.utcOffset.inMilliseconds;
  final localMinute = (now.millisecondsSinceEpoch + offsetMs) ~/ minuteMs;
  final today = (localMinute / dayMinutes).floor();
  return [
    for (var day = today - days + 1; day <= today; day++)
      for (final MapEntry(key: meal, value: minute)
          in model.mealsOn(day).entries)
        if (DateTime.fromMillisecondsSinceEpoch(
              ((day * dayMinutes + minute) * minuteMs).round() - offsetMs,
              isUtc: true,
            )
            case final time when !time.isAfter(now))
          MealEntry(
            id: 'demo-meal-$day-$meal',
            time: time,
            utcOffset: model.utcOffset,
            title: _titles[meal][day % _titles[meal].length],
          ),
  ];
}

const _titles = [
  ['Oatmeal with berries', 'Eggs and toast', 'Yogurt and granola'],
  ['Chicken salad', 'Turkey sandwich', 'Lentil soup', 'Rice bowl'],
  ['Salmon and rice', 'Pasta', 'Vegetable stir-fry', 'Tacos'],
  ['Apple', 'Crackers and cheese'],
];
