import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:steady_core/steady_core.dart';
import 'package:steady_ui/steady_ui.dart' show GlucoseChart, SheetScaffold;

import 'e2e_dependencies.dart';
import 'flow_helpers.dart';

/// Logging flows, shared by headless and device e2e (see shell_flows.dart).

const _onboarded = AppSettings(
  activeSource: SourceId.demo,
  disclaimerAccepted: true,
  onboardingComplete: true,
);

Future<void> _type(WidgetTester tester, String key, String text) async {
  final field = find.descendant(
    of: find.byKey(Key(key)),
    matching: find.byType(EditableText),
  );
  await tester.enterText(
    field.evaluate().isEmpty ? find.byKey(Key(key)) : field,
    text,
  );
  await tester.pumpAndSettle();
}

/// Scrolls the open sheet until [key] is built, then taps it.
Future<void> _tapInSheet(WidgetTester tester, String key) async {
  await tester.scrollUntilVisible(
    find.byKey(Key(key)),
    200,
    scrollable: find
        .descendant(
          of: find.byType(SheetScaffold),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
  await tapKey(tester, key);
}

String _fieldText(WidgetTester tester, String key) => tester
    .widget<EditableText>(
      find.descendant(
        of: find.byKey(Key(key)),
        matching: find.byType(EditableText),
      ),
    )
    .controller
    .text;

/// Log a meal from Home; it appears under the chart, on the chart and in
/// storage.
Future<void> logMealFromHome(WidgetTester tester) async {
  final deps = e2eDependencies(settings: _onboarded);
  await startApp(tester, deps);
  expect(find.text('Greek yogurt, berries', skipOffstage: false), findsNothing);

  await tapKey(tester, 'today.log');
  expect(find.text('Now, 09:41'), findsOneWidget);
  await _type(tester, 'log.title', 'Greek yogurt, berries');
  await tester.tap(find.text('Large'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Save'));
  await tester.pumpAndSettle();

  // The sheet closed and the meal is on Home.
  expect(find.text('Save'), findsNothing);
  final row = find.text('Greek yogurt, berries');
  await reveal(tester, row);
  expect(row, findsOneWidget);
  expect(find.text('No notable rise so far'), findsOneWidget);
  expect(
    tester
        .widget<GlucoseChart>(
          find.byKey(const Key('today.chart'), skipOffstage: false),
        )
        .events
        .map((e) => e.label),
    contains('Greek yogurt, berries'),
  );

  final stored = await deps.logs.range(
    e2eNow.subtract(const Duration(days: 1)).toUtc(),
    e2eNow.add(const Duration(days: 1)).toUtc(),
  );
  final meal = stored.single as MealEntry;
  expect(meal.title, 'Greek yogurt, berries');
  expect(meal.tags, contains('portion:large'));
  expect(meal.time, e2eNow.toUtc());
  expect(meal.utcOffset, e2eNow.timeZoneOffset);

  // Logging again offers it as a recent meal.
  await tapKey(tester, 'today.log');
  await _tapInSheet(tester, 'log.recent.0');
  expect(_fieldText(tester, 'log.title'), 'Greek yogurt, berries');
  await tester.tap(find.text('Cancel'));
  await tester.pumpAndSettle();
  expect(find.text('Cancel'), findsNothing);
  await endApp(tester);
}

/// Log an activity, edit its duration from its row on Home, then delete it.
Future<void> logActivityEditAndDelete(WidgetTester tester) async {
  final deps = e2eDependencies(settings: _onboarded);
  await startApp(tester, deps);

  await tapKey(tester, 'today.log');
  await tester.tap(find.text('Activity'));
  await tester.pumpAndSettle();
  await tapKey(tester, 'log.activity.cycle');
  await tester.tap(find.bySemanticsLabel('More'));
  await tester.pumpAndSettle();
  expect(find.text('35 min'), findsOneWidget);
  await tester.tap(find.text('Save'));
  await tester.pumpAndSettle();

  final id = (await deps.logs.range(
    e2eNow.subtract(const Duration(days: 1)).toUtc(),
    e2eNow.add(const Duration(days: 1)).toUtc(),
  )).single.id;
  final row = find.byKey(Key('today.moment.$id'));
  await reveal(tester, row);
  expect(find.descendant(of: row, matching: find.text('Cycling')), findsOne);
  expect(find.descendant(of: row, matching: find.text('35 min')), findsOne);

  await tapKey(tester, 'today.moment.$id');
  expect(find.text('Edit'), findsOneWidget);
  await tester.tap(find.bySemanticsLabel('Less'));
  await tester.pumpAndSettle();
  await tester.tap(find.bySemanticsLabel('Less'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Save'));
  await tester.pumpAndSettle();
  await reveal(tester, row);
  expect(find.descendant(of: row, matching: find.text('25 min')), findsOne);

  await tapKey(tester, 'today.moment.$id');
  await _tapInSheet(tester, 'log.delete');
  await tapKey(tester, 'log.delete.confirm');
  expect(row, findsNothing);
  expect(find.text('Cycling', skipOffstage: false), findsNothing);
  expect(await deps.logs.byId(id), isNull);
  await endApp(tester);
}
