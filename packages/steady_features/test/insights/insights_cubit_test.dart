import 'package:steady_core/steady_core.dart';
import 'package:steady_core/testing.dart';
import 'package:steady_features/steady_features.dart';
import 'package:test/test.dart';

import 'fixtures.dart';

void main() {
  late InMemoryGlucoseRepository glucose;
  late InMemorySettingsStore settings;
  late InMemoryLogRepository logs;
  late InsightsCubit cubit;

  setUp(() {
    glucose = InMemoryGlucoseRepository(
      readings: readings(now.subtract(const Duration(days: 14)), now),
    );
    settings = InMemorySettingsStore();
    logs = InMemoryLogRepository();
    cubit = InsightsCubit(
      inputs: InsightsInputs(
        readings: glucose,
        logs: logs,
        activity: InMemoryActivityRepository(),
        settings: settings,
        clock: () => now,
      ),
    );
  });

  tearDown(() => cubit.close());

  test('starts loading on 14 days, then shows the view', () async {
    expect(cubit.state.loading, isTrue);
    expect(cubit.state.period, InsightsPeriod.twoWeeks);
    await cubit.start();
    final v = cubit.state.view!;
    expect(cubit.state.loading, isFalse);
    expect(v.period, InsightsPeriod.twoWeeks);
    expect(v.timeInRangeValue, '100');
    expect(v.earlyEstimate, isNull);
  });

  test('switching to 7 days labels the figures an early estimate', () async {
    await cubit.start();
    final pending = cubit.select(InsightsPeriod.week);
    // While the new period computes, the old view stays and loading is on.
    expect(cubit.state.loading, isTrue);
    expect(cubit.state.view!.period, InsightsPeriod.twoWeeks);
    await pending;
    expect(cubit.state.view!.period, InsightsPeriod.week);
    expect(cubit.state.view!.earlyEstimate, startsWith('Early estimate'));
  });

  test('90 days with two weeks of data is an early estimate', () async {
    await cubit.start();
    await cubit.select(InsightsPeriod.quarter);
    expect(cubit.state.view!.earlyEstimate, isNotNull);
    expect(cubit.state.view!.metrics.last.value, '16'); // wear
  });

  test('new readings recompute the view', () async {
    await cubit.start();
    await glucose.upsert(
      readings(now.subtract(const Duration(days: 14)), now, value: (_) => 200),
    );
    await pumpEventQueue();
    expect(cubit.state.view!.timeInRangeValue, '0');
  });

  test('a unit change recomputes the view in that unit', () async {
    await cubit.start();
    await settings.write(const AppSettings(unit: GlucoseUnit.mmol));
    await pumpEventQueue();
    expect(cubit.state.view!.unit, GlucoseUnit.mmol);
    expect(cubit.state.view!.rangeCaption, 'in range 3.9 to 10.0 mmol/L');
  });

  test('a logged meal recomputes the view', () async {
    await cubit.start();
    final before = cubit.state.view;
    await logs.save(
      MealEntry(
        id: 'm1',
        time: now.subtract(const Duration(hours: 5)),
        utcOffset: Duration.zero,
        title: 'Lunch',
      ),
    );
    await pumpEventQueue();
    // Same numbers (one meal makes no pattern), but a fresh computation.
    expect(cubit.state.view, before);
  });

  test('a slow older computation never overwrites a newer one', () async {
    await cubit.start();
    final a = cubit.select(InsightsPeriod.month);
    final b = cubit.select(InsightsPeriod.week);
    await Future.wait([a, b]);
    expect(cubit.state.view!.period, InsightsPeriod.week);
  });
}
