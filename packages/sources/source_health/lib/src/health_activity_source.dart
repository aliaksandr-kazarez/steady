import 'package:steady_core/steady_core.dart';

import 'activity_mapping.dart';
import 'health_gateway.dart';

/// Steps, workouts and sleep from Apple Health or Health Connect. Uses the
/// access granted in the glucose setup flow; a kind without access comes
/// back empty rather than failing the others.
final class HealthActivitySource implements ActivitySource {
  HealthActivitySource({required this.gateway});

  final HealthGateway gateway;

  @override
  SourceId get id => SourceId.health;

  @override
  Future<List<ActivitySample>> fetch(DateTime from, DateTime to) async {
    if (!from.isBefore(to)) return const [];
    final out = <ActivitySample>[];
    for (final kind in ActivitySampleKind.values) {
      final List<HealthActivityRecord> records;
      try {
        records = await gateway.readActivity(kind, from, to);
      } on SourceException catch (e) {
        if (e.kind == SourceErrorKind.permissionDenied) continue;
        rethrow;
      }
      out.addAll(mapActivityRecords(kind, records, from: from, to: to));
    }
    out.sort((a, b) {
      final byStart = a.start.compareTo(b.start);
      return byStart != 0 ? byStart : a.kind.index.compareTo(b.kind.index);
    });
    return out;
  }
}
