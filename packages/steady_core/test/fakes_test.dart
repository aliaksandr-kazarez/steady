import 'package:steady_core/contracts.dart';
import 'package:steady_core/steady_core.dart';
import 'package:steady_core/testing.dart';
import 'package:test/test.dart';

void main() {
  final t0 = DateTime.utc(2026, 3, 1, 8);
  List<GlucoseReading> readings() => [
    for (var m = 0; m < 120; m += 5)
      GlucoseReading(
        time: t0.add(Duration(minutes: m)),
        mgdl: 100.0 + m,
        source: const SourceId('fake'),
      ),
  ];
  final window = TimeRange(t0, t0.add(const Duration(hours: 2)));

  glucoseSourceContract(
    name: 'FakeGlucoseSource (live)',
    create: () => FakeGlucoseSource(readings: readings()),
    window: window,
    emitLive: (source) => (source as FakeGlucoseSource).emitLive([
      GlucoseReading(
        time: t0.add(const Duration(hours: 2, minutes: 1)),
        mgdl: 140,
        kind: ReadingKind.live,
        source: source.id,
      ),
    ]),
  );
  glucoseSourceContract(
    name: 'FakeGlucoseSource (not live)',
    create: () => FakeGlucoseSource(
      readings: readings(),
      capabilities: const SourceCapabilities(live: false),
    ),
    window: window,
  );
  glucoseRepositoryContract(
    name: 'in memory',
    create: InMemoryGlucoseRepository.new,
  );
  logRepositoryContract(name: 'in memory', create: InMemoryLogRepository.new);
  activityRepositoryContract(
    name: 'in memory',
    create: InMemoryActivityRepository.new,
  );
  derivedCacheContract(name: 'in memory', create: InMemoryDerivedCache.new);
  settingsStoreContract(name: 'in memory', create: InMemorySettingsStore.new);
  workoutImportStoreContract(
    name: 'in memory',
    create: InMemoryWorkoutImportStore.new,
  );

  group('FakeGlucoseSource', () {
    test('records fetches, can fail, and stamps its id on readings', () async {
      final source = FakeGlucoseSource(id: SourceId.health);
      source.add([
        GlucoseReading(time: t0, mgdl: 100, source: const SourceId('other')),
      ]);
      expect(
        (await source.fetch(window.start, window.end)).single.source,
        SourceId.health,
      );
      expect(source.fetchCalls, [(window.start, window.end)]);
      source.fetchError = const SourceException(SourceErrorKind.network);
      await expectLater(
        source.fetch(window.start, window.end),
        throwsA(isA<SourceException>()),
      );
      source.setStatus(const SourceStatus.error(SourceErrorKind.network));
      expect((await source.status.first).error, SourceErrorKind.network);
    });
  });

  test('FakeActivitySource filters by start', () async {
    final source = FakeActivitySource(
      samples: [
        ActivitySample(
          start: t0,
          end: t0.add(const Duration(minutes: 15)),
          kind: ActivitySampleKind.steps,
          value: 500,
        ),
      ],
    );
    expect(await source.fetch(window.start, window.end), hasLength(1));
    expect(await source.fetch(window.end, window.end), isEmpty);
  });

  test('FakeClock and sequentialIds', () {
    final clock = FakeClock(t0);
    final Clock asClock = clock.call;
    clock.advance(const Duration(minutes: 5));
    expect(asClock(), t0.add(const Duration(minutes: 5)));
    clock.set(t0);
    expect(clock.now, t0);
    final IdGenerator ids = sequentialIds();
    expect([ids(), ids()], ['id-1', 'id-2']);
  });

  test('secret, sync-state and content fakes', () async {
    final secrets = InMemorySecretStore();
    await secrets.write('token', 'abc');
    expect(await secrets.read('token'), 'abc');
    await secrets.delete('token');
    await secrets.delete('token');
    expect(await secrets.read('token'), isNull);

    final sync = InMemorySyncStateStore();
    expect(await sync.read(SourceId.health), isNull);
    final state = SyncState(source: SourceId.health, cursor: t0);
    await sync.write(state);
    expect(await sync.read(SourceId.health), state);

    final snack = Snack(
      id: 's1',
      title: 'What time in range means',
      body: 'Text',
      topics: ['basics'],
      triggers: ['first_week'],
      sources: const [SnackSource(label: 'CDC', url: 'https://www.cdc.gov')],
    );
    final content = InMemoryContentRepository([snack]);
    expect(await content.all(), [snack]);
    expect(await content.byId('s1'), snack);
    expect(await content.byId('nope'), isNull);
    expect(await content.byTopic('basics'), [snack]);
    expect(await content.byTrigger('other'), isEmpty);
  });

  test('glance publishers', () async {
    final snapshot = GlanceSnapshot(
      generatedAt: t0,
      valueText: '--',
      unitLabel: 'mg/dL',
      isStale: true,
      targetLow: 70,
      targetHigh: 180,
    );
    await const NoopGlancePublisher().publish(snapshot);
    final recording = RecordingGlancePublisher();
    await recording.publish(snapshot);
    expect(recording.published, [snapshot]);
  });
}
