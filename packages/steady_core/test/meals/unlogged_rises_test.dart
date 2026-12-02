import 'package:steady_core/steady_core.dart';
import 'package:test/test.dart';

import '../metrics/fixtures.dart';
import 'meal_fixtures.dart';

RiseEvent rise(num start, num peak, {num? end}) => RiseEvent(
  span: span(start, end ?? peak + 60),
  baselineMgdl: 100,
  peakMgdl: 150,
  peakAt: at(peak),
  isOngoing: false,
);

void main() {
  // A rise from 10:00 that peaks at 10:40.
  final morning = rise(600, 640);

  test('a rise with no meal logged is returned', () {
    expect(unloggedRises([morning], const []), [morning]);
  });

  test('a meal up to 45 minutes before the rise accounts for it', () {
    expect(unloggedRises([morning], [meal('a', 555)]), isEmpty);
    expect(unloggedRises([morning], [meal('a', 554)]), [morning]);
  });

  test(
    'a meal logged during the climb accounts for it, after the peak not',
    () {
      expect(unloggedRises([morning], [meal('a', 640)]), isEmpty);
      expect(unloggedRises([morning], [meal('a', 641)]), [morning]);
    },
  );

  test('rises that start in the night are left out', () {
    final night = rise(180, 220);
    final atSix = rise(360, 400);
    expect(unloggedRises([night, atSix, morning], const []), [atSix, morning]);
  });

  test('works on detected rises', () {
    final series = GlucoseSeries.resolve([
      ...mealCurve(720, peak: 160),
      ...every(5, 910, 1000, (_) => 100),
      ...mealCurve(1030, peak: 150),
    ]);
    final rises = detectRises(series, span(600, 1300));
    expect(rises, hasLength(2));
    final unlogged = unloggedRises(rises, [meal('lunch', 715)]);
    expect(unlogged, [rises.last]);
  });
}
