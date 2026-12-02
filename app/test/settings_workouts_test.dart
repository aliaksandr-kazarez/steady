import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:steady_core/steady_core.dart';
import 'package:steady_core/testing.dart';
import 'package:steady_features/steady_features.dart';
import 'package:steady/app/content.dart';

import 'helpers/fakes.dart';
import 'helpers/pump_app.dart';

ImportedWorkout _walk() => ImportedWorkout(
  id: 'w1',
  start: testNow.subtract(const Duration(hours: 2)),
  end: testNow.subtract(const Duration(hours: 1)),
  kind: ActivityKind.walk,
);

void main() {
  Future<void> openSettings(
    WidgetTester tester,
    WorkoutSource? source, {
    SleepSource? sleep,
    StepsSource? steps,
    UrlOpener? openUrl,
  }) async {
    await useTallSurface(tester);
    await tester.pumpSteadyApp(
      dependencies: fakeDependencies(
        settings: onboarded,
        workouts: source,
        sleep: sleep,
        steps: steps,
        openUrl: openUrl,
        healthAccessUrl: Uri.parse('app-settings:'),
      ),
    );
    await tester.tapKey('tab.settings');
  }

  CupertinoSwitch toggle(WidgetTester tester) =>
      tester.widget(find.byKey(const Key('settings.workouts')));

  testWidgets('without a health store there are no import rows', (
    tester,
  ) async {
    await openSettings(tester, null);
    expect(find.byKey(const Key('settings.data')), findsOneWidget);
    expect(find.byKey(const Key('settings.source')), findsOneWidget);
    expect(find.byKey(const Key('settings.workouts')), findsNothing);
    expect(find.byKey(const Key('settings.sleep')), findsNothing);
    expect(find.byKey(const Key('settings.steps')), findsNothing);
    expect(find.byKey(const Key('settings.health_access')), findsNothing);
    await tester.unmountApp();
  });

  testWidgets('turning it on imports workouts into the log', (tester) async {
    final source = FakeWorkoutSource(stored: [_walk()]);
    await openSettings(tester, source);
    expect(find.text('Workouts'), findsOneWidget);
    expect(toggle(tester).value, isFalse);
    expect(find.text(DataSourcesCopy.footer('Apple Health')), findsOneWidget);

    await tester.tapKey('settings.workouts');
    expect(source.accessRequests, 1);
    expect(toggle(tester).value, isTrue);

    await tester.tapKey('tab.home');
    final row = find.byKey(const Key('today.moment.workout-w1'));
    expect(row, findsOneWidget);
    expect(
      find.descendant(of: row, matching: find.text('60 min · Imported')),
      findsOneWidget,
    );

    // Off again: the switch is off and the walk stays.
    await tester.tapKey('tab.settings');
    await tester.tapKey('settings.workouts');
    expect(toggle(tester).value, isFalse);
    await tester.tapKey('tab.home');
    expect(row, findsOneWidget);
    await tester.unmountApp();
  });

  testWidgets('a declined sheet keeps it off and says where to allow it', (
    tester,
  ) async {
    final source = FakeWorkoutSource(name: 'Health Connect', grant: false);
    await openSettings(tester, source);
    await tester.tapKey('settings.workouts');
    expect(toggle(tester).value, isFalse);
    expect(
      find.text(
        'Steady can’t read workouts yet. Allow Workouts for Steady in '
        'Health Connect, then try again.',
      ),
      findsOneWidget,
    );
    await tester.unmountApp();
  });

  testWidgets('sleep: turning it on reads nights onto Home', (tester) async {
    final night = ActivitySample(
      start: testNow.subtract(const Duration(hours: 11)),
      end: testNow.subtract(const Duration(hours: 4)),
      kind: ActivitySampleKind.sleep,
      value: 400,
    );
    final sleep = FakeSleepSource(stored: [night]);
    await openSettings(tester, FakeWorkoutSource(), sleep: sleep);
    CupertinoSwitch sleepSwitch() =>
        tester.widget(find.byKey(const Key('settings.sleep')));
    expect(sleepSwitch().value, isFalse);
    await tester.tapKey('settings.sleep');
    expect(sleep.accessRequests, 1);
    expect(sleepSwitch().value, isTrue);

    await tester.tapKey('tab.home');
    final row = find.byKey(
      Key('today.moment.sleep-${night.start.millisecondsSinceEpoch}'),
    );
    await tester.scrollUntilVisible(
      row,
      200,
      scrollable: find.descendant(
        of: find.byKey(const Key('page.scroll')),
        matching: find.byType(Scrollable),
      ),
    );
    expect(
      find.descendant(of: row, matching: find.text('Sleep')),
      findsOneWidget,
    );
    await tester.unmountApp();
  });

  testWidgets('steps: turning it on shows the day\'s steps on Home', (
    tester,
  ) async {
    final morning = DateTime(testNow.year, testNow.month, testNow.day, 8);
    final steps = FakeStepsSource(
      stored: [
        ActivitySample(
          start: morning,
          end: morning.add(const Duration(hours: 1)),
          kind: ActivitySampleKind.steps,
          value: 2400,
        ),
      ],
    );
    await openSettings(tester, FakeWorkoutSource(), steps: steps);
    CupertinoSwitch stepsSwitch() =>
        tester.widget(find.byKey(const Key('settings.steps')));
    expect(find.text('Steps'), findsOneWidget);
    expect(stepsSwitch().value, isFalse);
    await tester.tapKey('settings.steps');
    expect(steps.accessRequests, 1);
    expect(stepsSwitch().value, isTrue);

    await tester.tapKey('tab.home');
    final day = DateTime(testNow.year, testNow.month, testNow.day);
    final row = find.byKey(
      Key('today.moment.steps-${day.toUtc().millisecondsSinceEpoch}'),
    );
    await tester.scrollUntilVisible(
      row,
      200,
      scrollable: find.descendant(
        of: find.byKey(const Key('page.scroll')),
        matching: find.byType(Scrollable),
      ),
    );
    expect(
      find.descendant(
        of: row,
        matching: find.text('2,400 so far · Most from 08:00 to 09:00'),
      ),
      findsOneWidget,
    );
    await tester.unmountApp();
  });

  testWidgets('steps: declined access says where to allow it', (tester) async {
    final steps = FakeStepsSource(grant: false);
    await openSettings(tester, FakeWorkoutSource(), steps: steps);
    await tester.tapKey('settings.steps');
    CupertinoSwitch stepsSwitch() =>
        tester.widget(find.byKey(const Key('settings.steps')));
    expect(stepsSwitch().value, isFalse);
    expect(find.text(StepsImportCopy.declined('Apple Health')), findsOneWidget);
    await tester.unmountApp();
  });

  testWidgets('the health access row opens the system settings', (
    tester,
  ) async {
    final opened = <Uri>[];
    await openSettings(
      tester,
      FakeWorkoutSource(),
      sleep: FakeSleepSource(),
      openUrl: (u) async {
        opened.add(u);
        return true;
      },
    );
    expect(find.text('Apple Health access'), findsOneWidget);
    await tester.tapKey('settings.health_access');
    expect(opened, [Uri.parse('app-settings:')]);
    await tester.unmountApp();
  });
}
