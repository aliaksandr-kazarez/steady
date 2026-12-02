import 'package:steady_core/steady_core.dart';

import 'activity_mapping.dart';
import 'health_gateway.dart';

/// Hourly step totals from Apple Health or Health Connect. Works whichever
/// glucose source is active: it asks only for steps. The store merges
/// phone and watch counts itself, so nothing is counted twice.
final class HealthStepsSource implements StepsSource {
  HealthStepsSource({required this.gateway});

  final HealthGateway gateway;

  @override
  String get name => gateway.platform.label;

  @override
  Future<bool> requestAccess() => gateway.requestStepsAccess();

  @override
  Future<List<ActivitySample>> steps(DateTime from, DateTime to) async {
    if (!from.isBefore(to)) return const [];
    final List<HealthActivityRecord> records;
    try {
      records = await gateway.readActivity(ActivitySampleKind.steps, from, to);
    } on SourceException catch (e) {
      // Health Connect says so when access is off; that is an empty store.
      if (e.kind == SourceErrorKind.permissionDenied) return const [];
      rethrow;
    }
    return mapActivityRecords(
      ActivitySampleKind.steps,
      records,
      from: from,
      to: to,
    );
  }
}
