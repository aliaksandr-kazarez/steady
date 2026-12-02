import 'dart:convert';
import 'dart:io';

import 'package:health/health.dart';

/// Loads a recorded payload from `test/fixtures/` as plugin data points,
/// parsed by the plugin's own native-map parser.
List<HealthDataPoint> loadPoints(
  String file,
  String key,
  HealthDataType type, {
  String? unit,
}) {
  final json = jsonDecode(
    File('test/fixtures/$file').readAsStringSync(),
  ) as Map<String, Object?>;
  return [
    for (final raw in json[key]! as List<Object?>)
      HealthDataPoint.fromHealthDataPoint(type, raw, unit),
  ];
}
