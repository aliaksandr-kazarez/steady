import 'package:flutter_test/flutter_test.dart';
import 'package:source_health/source_health.dart';
import 'package:source_health/testing.dart';
import 'package:steady_core/steady_core.dart';

void main() {
  final from = DateTime.utc(2026, 11, 30, 8);
  final to = DateTime.utc(2026, 11, 30, 12);

  HealthActivityRecord hour(String id, int h, double steps) =>
      HealthActivityRecord(
        id: id,
        kind: ActivitySampleKind.steps,
        start: DateTime.utc(2026, 11, 30, h),
        end: DateTime.utc(2026, 11, 30, h + 1),
        value: steps,
        sourceId: 'store',
      );

  late FakeHealthGateway gateway;
  late HealthStepsSource source;

  setUp(() {
    gateway = FakeHealthGateway(
      activity: [hour('a', 8, 1200), hour('b', 9, 0), hour('c', 10, 340.4)],
    );
    source = HealthStepsSource(gateway: gateway);
  });

  test('is named after the store', () {
    expect(source.name, 'Apple Health');
  });

  test('asks for steps only', () async {
    expect(await source.requestAccess(), isTrue);
    expect(gateway.stepsAccessRequests, 1);
    expect(gateway.accessRequests, 0);
    expect(gateway.sleepAccessRequests, 0);
    expect(gateway.workoutAccessRequests, 0);
  });

  test('reads hourly totals and drops empty hours', () async {
    final out = await source.steps(from, to);
    expect(out.map((s) => s.value), [1200, 340]);
    expect(out.every((s) => s.kind == ActivitySampleKind.steps), isTrue);
    expect(await source.steps(to, from), isEmpty);
  });

  test('denied access reads as no steps; other errors throw', () async {
    gateway.failure = const SourceException(SourceErrorKind.permissionDenied);
    expect(await source.steps(from, to), isEmpty);
    gateway.failure = const SourceException(SourceErrorKind.network);
    expect(source.steps(from, to), throwsA(isA<SourceException>()));
  });
}
