import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:steady_core/steady_core.dart';

import 'e2e_dependencies.dart';
import 'flow_helpers.dart';

/// An onboarded person with sample data opens Insights, switches the
/// period, opens a "What is this?" sheet, then opens the weekly summary,
/// pages back a week and shares it as a PDF.
Future<void> browseInsightsAndShareWeek(WidgetTester tester) async {
  final sharer = RecordingSharer();
  final deps = e2eDependencies(
    settings: const AppSettings(
      activeSource: SourceId.demo,
      disclaimerAccepted: true,
      onboardingComplete: true,
    ),
    sharer: sharer,
  );
  await startApp(tester, deps);
  await tester.tap(find.text('Insights'));
  await tester.pumpAndSettle();

  // 14 days by default: the sample data covers it, so no early estimate.
  expect(find.byKey(const Key('insights.period')), findsOneWidget);
  expect(find.text('in range 70 to 180 mg/dL'), findsOneWidget);
  expect(find.byKey(const Key('insights.early')), findsNothing);
  expect(find.byKey(const Key('insights.agp')), findsOneWidget);

  // 90 days with two weeks of data is an early estimate.
  await tester.tap(find.text('90D'));
  await tester.pumpAndSettle();
  expect(find.byKey(const Key('insights.early')), findsOneWidget);
  final basis = find.textContaining(
    'Based on sensor data from the last 90 days.',
  );
  await reveal(tester, basis);
  expect(basis, findsOneWidget);

  await tapKey(tester, 'insights.metric.gmi');
  expect(find.byKey(const Key('insights.info')), findsOneWidget);
  expect(find.textContaining('not a lab test'), findsOneWidget);
  await tapKey(tester, 'insights.info.done');
  expect(find.byKey(const Key('insights.info')), findsNothing);

  await tapKey(tester, 'insights.weekly');
  expect(find.text('Weekly summary'), findsWidgets);
  expect(find.text('Last week'), findsOneWidget);
  expect(find.text('23 TO 29 NOV 2026'), findsOneWidget);
  expect(find.text('Time in range (70 to 180 mg/dL)'), findsOneWidget);

  await tester.tap(find.bySemanticsLabel('Next week'));
  await tester.pumpAndSettle();
  expect(find.text('This week'), findsOneWidget);
  expect(find.textContaining('So far, up to '), findsOneWidget);
  await tester.tap(find.bySemanticsLabel('Previous week'));
  await tester.pumpAndSettle();
  expect(find.text('Last week'), findsOneWidget);

  await tapKey(tester, 'weekly.share');
  final shared = sharer.shared.single;
  expect(shared.fileName, 'steady-week-2026-11-23.pdf');
  expect(shared.subject, 'Steady weekly summary, 23 to 29 Nov 2026');
  expect(String.fromCharCodes(shared.bytes.take(5)), '%PDF-');

  await tapKey(tester, 'page.back');
  expect(find.byKey(const Key('insights.weekly')), findsOneWidget);
  await endApp(tester);
}
