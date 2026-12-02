@Tags(['golden'])
library;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:steady_core/steady_core.dart';

import '../helpers/fakes.dart';
import '../helpers/pump_app.dart';

/// One golden per logging screen state, in dark (the default); the meal
/// sheet and the day's list on Home also in light and at 1.6x text.
void main() {
  DateTime at(int day, int h, int m) => DateTime(2026, 11, day, h, m);

  MealEntry meal(String id, String title, DateTime t, [String? portion]) =>
      MealEntry(
        id: id,
        time: t,
        utcOffset: t.timeZoneOffset,
        title: title,
        tags: [?portion],
      );

  final history = <LogEntry>[
    meal('y1', 'Oatmeal', at(29, 7, 35)),
    meal('y2', 'Chicken salad', at(29, 12, 40)),
    meal('y3', 'Pasta', at(28, 19, 10), 'portion:large'),
    meal('t1', 'Eggs and toast', at(30, 8, 10), 'portion:small'),
    ActivityEntry(
      id: 't2',
      time: at(30, 7, 0),
      utcOffset: at(30, 7, 0).timeZoneOffset,
      kind: ActivityKind.walk,
      duration: const Duration(minutes: 30),
    ),
    NoteEntry(
      id: 't3',
      time: at(30, 9, 5),
      utcOffset: at(30, 9, 5).timeZoneOffset,
      note: 'Slept badly, Sleep',
    ),
  ];

  Future<void> shot(WidgetTester tester, String name) async {
    await expectLater(
      find.byType(CupertinoApp),
      matchesGoldenFile('log/$name.png'),
    );
  }

  Future<void> openHome(
    WidgetTester tester, {
    List<LogEntry> logs = const [],
    Brightness brightness = Brightness.dark,
    double textScale = 1,
    DateTime? now,
  }) async {
    await usePhoneSurface(tester);
    await tester.pumpSteadyApp(
      dependencies: fakeDependencies(settings: onboarded, logs: logs, now: now),
      brightness: brightness,
      textScale: textScale,
    );
  }

  /// Scrolls Home so the day's list is on screen.
  Future<void> showList(WidgetTester tester) async {
    await tester.drag(
      find.byKey(const Key('today.chart')),
      const Offset(0, -420),
    );
    await tester.pumpAndSettle();
  }

  for (final (name, b, scale) in [
    ('home_day', Brightness.dark, 1.0),
    ('home_day_light', Brightness.light, 1.0),
    ('home_day_large', Brightness.dark, 1.6),
  ]) {
    testWidgets(name, (tester) async {
      await openHome(tester, logs: history, brightness: b, textScale: scale);
      await showList(tester);
      await shot(tester, name);
      await tester.unmountApp();
    });
  }

  testWidgets('home_past_day', (tester) async {
    await openHome(tester, logs: history);
    await tester.tapKey('today.earlier');
    await showList(tester);
    await shot(tester, 'home_past_day');
    await tester.unmountApp();
  });

  for (final (name, b, scale) in [
    ('sheet_meal', Brightness.dark, 1.0),
    ('sheet_meal_light', Brightness.light, 1.0),
    ('sheet_meal_large', Brightness.dark, 1.6),
  ]) {
    testWidgets(name, (tester) async {
      await openHome(tester, logs: history, brightness: b, textScale: scale);
      await tester.tapKey('today.log');
      await shot(tester, name);
      await tester.unmountApp();
    });
  }

  testWidgets('sheet_meal_filled', (tester) async {
    await openHome(tester);
    await tester.tapKey('today.log');
    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('log.title')),
        matching: find.byType(EditableText),
      ),
      'Greek yogurt, berries',
    );
    await tester.tap(find.text('Small'));
    await tester.pumpAndSettle();
    await shot(tester, 'sheet_meal_filled');
    await tester.unmountApp();
  });

  testWidgets('sheet_activity', (tester) async {
    await openHome(tester);
    await tester.tapKey('today.log');
    await tester.tap(find.text('Activity'));
    await tester.pumpAndSettle();
    await shot(tester, 'sheet_activity');
    await tester.unmountApp();
  });

  testWidgets('sheet_note', (tester) async {
    await openHome(tester);
    await tester.tapKey('today.log');
    await tester.tap(find.text('Note'));
    await tester.pumpAndSettle();
    await tester.tapKey('log.tag.Stress');
    await shot(tester, 'sheet_note');
    await tester.unmountApp();
  });

  testWidgets('sheet_edit', (tester) async {
    await openHome(tester, logs: history);
    await showList(tester);
    await tester.tapKey('today.moment.t1');
    await shot(tester, 'sheet_edit');
    await tester.unmountApp();
  });

  testWidgets('sheet_time_picker', (tester) async {
    // The wheel labels the real current date "Today" (it reads the system
    // clock, not ours), so the sheet opens on a fixed day well away from
    // any date this test runs on.
    await openHome(tester, now: DateTime(2026, 6, 15, 9, 41));
    await tester.tapKey('today.log');
    await tester.tapKey('log.time');
    await shot(tester, 'sheet_time_picker');
    await tester.unmountApp();
  });

  testWidgets('sheet_delete_confirm', (tester) async {
    await openHome(tester, logs: history);
    await showList(tester);
    await tester.tapKey('today.moment.t2');
    await tester.scrollUntilVisible(
      find.byKey(const Key('log.delete')),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tapKey('log.delete');
    await shot(tester, 'sheet_delete_confirm');
    await tester.unmountApp();
  });
}
