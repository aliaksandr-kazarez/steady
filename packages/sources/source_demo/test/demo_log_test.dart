import 'package:source_demo/source_demo.dart';
import 'package:test/test.dart';

void main() {
  final now = DateTime.utc(2026, 11, 30, 17, 41);

  test('logs breakfast, lunch and dinner on full past days', () {
    const model = DemoModel();
    final log = demoMealLog(model, now, days: 3);
    final byDay = <String, int>{};
    for (final m in log) {
      final d = m.wallTime;
      byDay.update('${d.month}-${d.day}', (n) => n + 1, ifAbsent: () => 1);
    }
    expect(byDay['11-28'], inInclusiveRange(3, 4));
    expect(byDay['11-29'], inInclusiveRange(3, 4));
  });

  test('leaves out meals after now and stays in the window', () {
    const model = DemoModel(utcOffset: Duration(hours: 5, minutes: 30));
    final log = demoMealLog(model, now, days: 14);
    expect(log, isNotEmpty);
    for (final m in log) {
      expect(m.time.isAfter(now), isFalse);
      expect(now.difference(m.time).inDays, lessThan(14));
      expect(m.title, isNotEmpty);
    }
    expect(log.map((m) => m.id).toSet(), hasLength(log.length));
  });

  test('each meal sits just before a rise in the curve', () {
    const model = DemoModel();
    for (final m in demoMealLog(model, now, days: 2)) {
      final before = model.valueAt(m.time);
      final peak = [
        for (var t = 20; t <= 90; t += 5)
          model.valueAt(m.time.add(Duration(minutes: t))),
      ].reduce((a, b) => a > b ? a : b);
      expect(peak, greaterThan(before), reason: m.title);
    }
  });
}
