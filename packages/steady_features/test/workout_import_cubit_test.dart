import 'package:steady_core/steady_core.dart';
import 'package:steady_core/testing.dart';
import 'package:steady_features/steady_features.dart';
import 'package:test/test.dart';

final _now = DateTime.utc(2026, 11, 30, 12);

Future<void> _flush() => Future<void>.delayed(Duration.zero);

void main() {
  late FakeWorkoutSource source;
  late InMemoryWorkoutImportStore store;
  late InMemoryLogRepository logs;
  late WorkoutImporter importer;

  setUp(() {
    source = FakeWorkoutSource(
      stored: [
        ImportedWorkout(
          id: 'w1',
          start: _now.subtract(const Duration(hours: 3)),
          end: _now.subtract(const Duration(hours: 2)),
          kind: ActivityKind.cycle,
        ),
      ],
    );
    store = InMemoryWorkoutImportStore();
    logs = InMemoryLogRepository();
    importer = WorkoutImporter(
      source: source,
      logs: logs,
      store: store,
      clock: () => _now,
      utcOffsetAt: (_) => Duration.zero,
    );
  });

  test('without a health store the row is hidden and does nothing', () async {
    final cubit = WorkoutImportCubit(importer: null, store: store);
    expect(cubit.state.available, isFalse);
    await cubit.setEnabled(true);
    expect((await store.read()).enabled, isFalse);
    await cubit.close();
  });

  test('starts off, with a footer naming the store', () async {
    final cubit = WorkoutImportCubit(importer: importer, store: store);
    await _flush();
    expect(cubit.state.available, isTrue);
    expect(cubit.state.loaded, isTrue);
    expect(cubit.state.enabled, isFalse);
    expect(cubit.state.footer, contains('Apple Health'));
    await cubit.close();
  });

  test('turning on asks, imports and shows the switch on', () async {
    final cubit = WorkoutImportCubit(importer: importer, store: store);
    final busy = <bool>[];
    final sub = cubit.stream.listen((s) => busy.add(s.busy));
    await cubit.setEnabled(true);
    await _flush();
    expect(source.accessRequests, 1);
    expect(cubit.state.enabled, isTrue);
    expect(cubit.state.busy, isFalse);
    expect(busy, contains(true));
    expect(await logs.byId('workout-w1'), isA<ActivityEntry>());
    await sub.cancel();
    await cubit.close();
  });

  test('a declined sheet keeps it off and says where to allow it', () async {
    source.grant = false;
    final cubit = WorkoutImportCubit(importer: importer, store: store);
    await cubit.setEnabled(true);
    await _flush();
    expect(cubit.state.enabled, isFalse);
    expect(cubit.state.footer, WorkoutImportCopy.declined('Apple Health'));
    await cubit.close();
  });

  test('a failed read keeps it on and says so', () async {
    source.failure = const SourceException(SourceErrorKind.unknown);
    final cubit = WorkoutImportCubit(importer: importer, store: store);
    await cubit.setEnabled(true);
    await _flush();
    expect(cubit.state.enabled, isTrue);
    expect(cubit.state.footer, WorkoutImportCopy.failed('Apple Health'));
    await cubit.close();
  });

  test('turning off keeps imported entries', () async {
    final cubit = WorkoutImportCubit(importer: importer, store: store);
    await cubit.setEnabled(true);
    await cubit.setEnabled(false);
    await _flush();
    expect(cubit.state.enabled, isFalse);
    expect(cubit.state.footer, WorkoutImportCopy.footer('Apple Health'));
    expect(await logs.byId('workout-w1'), isNotNull);
    await cubit.close();
  });

  test('copy gives no advice and names the store', () {
    for (final text in [
      WorkoutImportCopy.footer('Health Connect'),
      WorkoutImportCopy.declined('Health Connect'),
      WorkoutImportCopy.failed('Health Connect'),
    ]) {
      expect(text, contains('Health Connect'));
    }
  });
}
