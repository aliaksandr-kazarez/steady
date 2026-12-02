import 'package:flutter_test/flutter_test.dart';
import 'package:source_health/source_health.dart';
import 'package:source_health/testing.dart';
import 'package:steady_core/steady_core.dart';
import 'package:steady_core/testing.dart';

/// Connecting Apple Health end to end, below the UI: the source's setup
/// flow is answered the way the generic setup screen will answer it, the
/// connection survives a restart, and a day of readings comes back as the
/// series the app shows. Uses a fake store gateway, so it runs the same
/// headless and on a device without Health permissions.
///
/// Shared by `test/e2e/` and `integration_test/`.
Future<void> healthSourceFlow({DateTime? now}) async {
  final fixedNow = now ?? DateTime.utc(2026, 11, 30, 17, 41);
  final clock = FakeClock(fixedNow);
  final dayAgo = fixedNow.subtract(const Duration(days: 1));
  final gateway = FakeHealthGateway()
    ..addSeries(start: dayAgo, count: 288, valueAt: (i) => 95.0 + (i % 48))
    ..addSeries(
      start: dayAgo,
      count: 288,
      sourceId: 'com.example.second',
      sourceName: 'Second app',
    );
  final store = InMemorySecretStore();

  // First launch: needs setup.
  final source = HealthGlucoseSource(
    gateway: gateway,
    clock: clock.call,
    store: store,
  );
  await source.restore();
  expect((await source.status.first).state, SourceState.needsSetup);

  // Setup: explain, ask, connect.
  final flow = source.createSetupFlow();
  expect(flow.current, isA<SetupPermission>());
  await flow.submit(const SetupContinue());
  expect(flow.current, isA<SetupDone>());
  expect(flow.current.body, contains('288 glucose readings'));
  await flow.cancel();

  // Restart: connected again without a permission sheet.
  await source.dispose();
  final restarted = HealthGlucoseSource(
    gateway: gateway,
    clock: clock.call,
    store: store,
  );
  await restarted.restore();
  expect((await restarted.status.first).state, SourceState.connected);
  expect(gateway.accessRequests, 1);

  // A day of readings: two writers, one reading per time.
  final readings = await restarted.fetch(dayAgo, fixedNow);
  final series = GlucoseSeries(readings);
  expect(series.length, 288);
  expect(series.gaps(), isEmpty);
  expect(readings.every((r) => r.source == SourceId.health), isTrue);
  expect(restarted.currentDiagnostics.lastReport!.duplicates, 288);
  await restarted.dispose();
}
