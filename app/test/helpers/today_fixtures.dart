import 'package:steady/app/dependencies.dart';
import 'package:steady_core/steady_core.dart';
import 'package:steady_core/testing.dart';
import 'package:steady_features/steady_features.dart';

import 'fakes.dart';

const fakeSourceId = SourceId('fake');

/// A gentle curve every 5 minutes from [from] to [to], for sources the
/// demo cannot imitate (stale, no data).
List<GlucoseReading> fakeLine(DateTime from, DateTime to) => [
  for (var t = from; !t.isAfter(to); t = t.add(const Duration(minutes: 5)))
    GlucoseReading(
      time: t,
      mgdl: 118 + 14 * ((t.minute % 60) - 30).abs() / 30,
      kind: ReadingKind.history,
      source: fakeSourceId,
    ),
];

/// Onboarded, with a fake "Apple Health" source as the active one.
AppDependencies fakeSourceDependencies({
  List<GlucoseReading> readings = const [],
  FakeGlucoseSource? source,
}) => fakeDependencies(
  settings: onboarded.copyWith(activeSource: () => fakeSourceId),
  extraSources: [
    SourceOption(
      source: source ?? FakeGlucoseSource(id: fakeSourceId, readings: readings),
      name: 'Apple Health',
      description: 'Glucose another app saved to Health.',
    ),
  ],
);

/// Meals and a walk that line up with the demo curve at [testNow]:
/// breakfast starts today's rise, yesterday's dinner its evening one.
Future<void> seedDemoLog(AppDependencies deps) async {
  final day = DateTime(testNow.year, testNow.month, testNow.day);
  await deps.logs.save(
    MealEntry(
      id: 'breakfast',
      time: day.add(const Duration(hours: 7, minutes: 50)),
      utcOffset: testNow.timeZoneOffset,
      title: 'Oatmeal',
    ),
  );
  await deps.logs.save(
    ActivityEntry(
      id: 'walk',
      time: day.add(const Duration(hours: 8, minutes: 50)),
      utcOffset: testNow.timeZoneOffset,
      kind: ActivityKind.walk,
      duration: const Duration(minutes: 25),
    ),
  );
  await deps.logs.save(
    MealEntry(
      id: 'dinner',
      time: day.subtract(const Duration(hours: 5, minutes: 10)),
      utcOffset: testNow.timeZoneOffset,
      title: 'Pasta',
    ),
  );
}
