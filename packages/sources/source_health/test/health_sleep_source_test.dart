import 'package:flutter_test/flutter_test.dart';
import 'package:source_health/source_health.dart';
import 'package:source_health/testing.dart';
import 'package:steady_core/steady_core.dart';

void main() {
  final from = DateTime.utc(2026, 11, 29, 12);
  final to = DateTime.utc(2026, 11, 30, 12);

  HealthActivityRecord stage(String id, DateTime start, int minutes) =>
      HealthActivityRecord(
        id: id,
        kind: ActivitySampleKind.sleep,
        start: start,
        end: start.add(Duration(minutes: minutes)),
        value: minutes.toDouble(),
        sourceId: 'watch',
      );

  late FakeHealthGateway gateway;
  late HealthSleepSource source;

  setUp(() {
    final bed = DateTime.utc(2026, 11, 29, 22);
    gateway = FakeHealthGateway(
      activity: [
        stage('a', bed, 120),
        stage('b', bed.add(const Duration(minutes: 120)), 180),
      ],
    );
    source = HealthSleepSource(gateway: gateway);
  });

  test('is named after the store', () {
    expect(source.name, 'Apple Health');
  });

  test('asks for sleep only', () async {
    expect(await source.requestAccess(), isTrue);
    expect(gateway.sleepAccessRequests, 1);
    expect(gateway.accessRequests, 0);
    expect(gateway.workoutAccessRequests, 0);
  });

  test('reads the stages as one block of sleep', () async {
    final out = await source.sleep(from, to);
    expect(out, hasLength(1));
    expect(out.single.kind, ActivitySampleKind.sleep);
    expect(out.single.duration, const Duration(minutes: 300));
    expect(await source.sleep(to, from), isEmpty);
  });

  test('denied access reads as no sleep; other errors throw', () async {
    gateway.failure = const SourceException(SourceErrorKind.permissionDenied);
    expect(await source.sleep(from, to), isEmpty);
    gateway.failure = const SourceException(SourceErrorKind.network);
    expect(source.sleep(from, to), throwsA(isA<SourceException>()));
  });
}
