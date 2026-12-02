import 'package:steady_core/steady_core.dart';
import 'package:steady_features/steady_features.dart';
import 'package:test/test.dart';

void main() {
  const mgdl = Formats();
  const mmol = Formats(unit: GlucoseUnit.mmol, use24h: false);

  test('glucose values in both units', () {
    expect(mgdl.value(142.4), '142');
    expect(mgdl.glucose(142.4), '142 mg/dL');
    expect(mmol.value(142.4), '7.9');
    expect(mmol.glucose(142.4), '7.9 mmol/L');
    expect(mmol.glucose(180), '10.0 mmol/L');
    expect(mmol.glucose(70), '3.9 mmol/L');
  });

  test('changes have no sign and convert as differences', () {
    expect(mgdl.change(62), '62 mg/dL');
    expect(mgdl.change(-25.4), '25 mg/dL');
    expect(mmol.change(62), '3.4 mmol/L');
    expect(mmol.change(-30), '1.7 mmol/L');
  });

  test('spans', () {
    expect(mgdl.span(20, 60), '20 to 60 mg/dL');
    expect(mmol.span(20, 60), '1.1 to 3.3 mmol/L');
  });

  test('percentages', () {
    expect(mgdl.percent(0.724), '72%');
    expect(mgdl.percent(0.725), '73%');
    expect(mgdl.percent(1), '100%');
    expect(mgdl.percent(0), '0%');
    expect(mgdl.percentValue(6.84), '6.8%');
  });

  test('clock times, 24-hour and 12-hour', () {
    final t = DateTime(2026, 1, 15, 14, 5);
    expect(mgdl.time(t), '14:05');
    expect(mgdl.time(t.toUtc()), '14:05');
    expect(mmol.time(t), '2:05 PM');
    expect(mgdl.hourMinute(0), '00:00');
    expect(mgdl.hourMinute(24), '24:00');
    expect(mmol.hourMinute(0), '12:00 AM');
    expect(mmol.hourMinute(12), '12:00 PM');
    expect(mmol.hourMinute(18), '6:00 PM');
    expect(mmol.hourMinute(24), '12:00 AM');
    expect(mmol.hourMinute(9, 30), '9:30 AM');
  });

  test('durations', () {
    expect(mgdl.duration(const Duration(minutes: 45)), '45 min');
    expect(mgdl.duration(const Duration(hours: 2)), '2 h');
    expect(mgdl.duration(const Duration(minutes: 85)), '1 h 25 min');
    expect(mgdl.duration(const Duration(seconds: 89)), '1 min');
    expect(mgdl.duration(Duration.zero), '0 min');
  });

  test('counts', () {
    expect(mgdl.count(1, 'meal', 'meals'), '1 meal');
    expect(mgdl.count(4, 'meal', 'meals'), '4 meals');
  });
}
