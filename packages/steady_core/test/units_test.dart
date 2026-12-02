import 'package:steady_core/steady_core.dart';
import 'package:test/test.dart';

void main() {
  group('GlucoseUnit', () {
    test('mg/dL formats as a whole number', () {
      expect(GlucoseUnit.mgdl.format(123.6), '124');
    });

    test('mmol/L converts and keeps one decimal', () {
      expect(GlucoseUnit.mmol.format(180), '10.0');
      expect(GlucoseUnit.mmol.fromMgdl(90), closeTo(4.995, 0.001));
    });
  });

  test('startOfDay drops the time of day', () {
    expect(startOfDay(DateTime(2026, 11, 30, 18, 45)), DateTime(2026, 11, 30));
  });
}
