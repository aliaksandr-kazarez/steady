import 'package:steady_core/steady_core.dart';

import 'activity_mapping.dart';
import 'health_gateway.dart';

/// Time asleep from Apple Health or Health Connect. Works whichever
/// glucose source is active: it asks only for sleep.
final class HealthSleepSource implements SleepSource {
  HealthSleepSource({required this.gateway});

  final HealthGateway gateway;

  @override
  String get name => gateway.platform.label;

  @override
  Future<bool> requestAccess() => gateway.requestSleepAccess();

  @override
  Future<List<ActivitySample>> sleep(DateTime from, DateTime to) async {
    if (!from.isBefore(to)) return const [];
    final List<HealthActivityRecord> records;
    try {
      records = await gateway.readActivity(ActivitySampleKind.sleep, from, to);
    } on SourceException catch (e) {
      // Health Connect says so when access is off; that is an empty store.
      if (e.kind == SourceErrorKind.permissionDenied) return const [];
      rethrow;
    }
    return mapActivityRecords(
      ActivitySampleKind.sleep,
      records,
      from: from,
      to: to,
    );
  }
}
