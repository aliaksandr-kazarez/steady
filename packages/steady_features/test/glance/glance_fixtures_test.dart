import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:steady_core/steady_core.dart';
import 'package:steady_features/steady_features.dart';
import 'package:test/test.dart';

/// Sample snapshots for the native widget code: the iOS preview renderer
/// (`app/ios/SteadyWidgets/Preview/`) and the Android widget read these
/// files, so a change to the JSON shows up there. Rewrite them with
/// `UPDATE_GLANCE_FIXTURES=1 dart test test/glance/glance_fixtures_test.dart`
/// (in UTC: the clock times in the words are local).
const _src = SourceId('fake');
final _now = DateTime.utc(2026, 12, 2, 14, 41);

GlucoseSeries _curve(double Function(int minutesBefore) f, {int upTo = 0}) =>
    GlucoseSeries([
      for (var m = 12 * 60; m >= upTo; m -= 5)
        GlucoseReading(
          time: _now.subtract(Duration(minutes: m)),
          mgdl: f(m),
          source: _src,
        ),
    ]);

double _wave(int m) =>
    118 + 38 * math.sin(m / 70) + (m > 60 && m < 150 ? (150 - m) * 0.9 : 0);

Map<String, GlanceSnapshot> fixtures() {
  const c = GlanceComposer();
  return {
    'in_range': c.compose(_curve(_wave, upTo: 2), const AppSettings(), _now),
    'above_mmol': c.compose(
      _curve((m) => 150 + 50 * math.cos(m / 45)),
      const AppSettings(unit: GlucoseUnit.mmol),
      _now,
    ),
    'below': c.compose(
      _curve((m) => 90 - (m < 40 ? (40 - m) * 0.7 : 0), upTo: 4),
      const AppSettings(),
      _now,
    ),
    'stale': c.compose(_curve(_wave, upTo: 95), const AppSettings(), _now),
    'empty': c.compose(GlucoseSeries.empty, const AppSettings(), _now),
  };
}

void main() {
  final dir = Directory('test/glance/fixtures');
  final update = Platform.environment['UPDATE_GLANCE_FIXTURES'] == '1';
  final utc = _now.toLocal().timeZoneOffset == Duration.zero;

  for (final MapEntry(:key, :value) in fixtures().entries) {
    test('fixture $key matches the composer', () {
      final file = File('${dir.path}/$key.json');
      final json = const JsonEncoder.withIndent('  ').convert(value.toJson());
      if (update) {
        dir.createSync(recursive: true);
        file.writeAsStringSync('$json\n');
      }
      expect(file.readAsStringSync(), '$json\n');
      // And it reads back.
      expect(
        GlanceSnapshot.fromJson(
          jsonDecode(file.readAsStringSync()) as Map<String, Object?>,
        ),
        value,
      );
    }, skip: utc || update ? false : 'clock times in the words are local');
  }
}
