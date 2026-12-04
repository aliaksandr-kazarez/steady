import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:steady_core/steady_core.dart';

import 'e2e_dependencies.dart';
import 'flow_helpers.dart';

/// An onboarded person with sample data opens Insights, switches the
/// period, opens a "What is this?" sheet, then opens the weekly summary,
/// pages back a week and shares it as a glucose report PDF.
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
  await _until(tester, () => sharer.shared.isNotEmpty);
  final shared = sharer.shared.single;
  expect(shared.fileName, 'steady-report-2026-11-23-7d.pdf');
  expect(shared.subject, 'Steady glucose report, 23 to 29 Nov 2026');
  expect(String.fromCharCodes(shared.bytes.take(5)), '%PDF-');

  await tapKey(tester, 'page.back');
  expect(find.byKey(const Key('insights.weekly')), findsOneWidget);
  await endApp(tester);
}

/// An onboarded person with sample data opens Share report from Insights,
/// picks 30 days, types a name and shares the PDF; then picks 7 days and
/// shares again without a name.
Future<void> shareGlucoseReport(WidgetTester tester) async {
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
  final link = find.byKey(const Key('insights.report'));
  await reveal(tester, link);
  await tapKey(tester, 'insights.report');

  expect(find.text('Share report'), findsWidgets);
  expect(find.byKey(const Key('report.numbers')), findsOneWidget);
  final name = find.byKey(const Key('report.name'));
  await tester.tap(find.text('30D'));
  await _loaded(tester);
  expect(find.textContaining('30 days: '), findsOneWidget);

  await _type(tester, name, 'Sam Example');
  await tapKey(tester, 'report.share');
  await _until(tester, () => sharer.shared.isNotEmpty);
  final first = sharer.shared.single;
  expect(first.fileName, endsWith('-30d.pdf'));
  expect(first.subject, startsWith('Steady glucose report, '));
  expect(String.fromCharCodes(first.bytes.take(5)), '%PDF-');
  expect(find.text('The PDF could not be shared.'), findsNothing);

  // The name field sits below the fold on a small phone, so the page is
  // scrolled. Back up all the way: a switch that is only just in view can
  // sit under the pinned top bar, where a tap lands on the back button.
  final scroll = find
      .descendant(
        of: find.byKey(const Key('page.scroll')).last,
        matching: find.byType(Scrollable),
      )
      .first;
  await tester.scrollUntilVisible(
    find.byKey(const Key('report.period')),
    -200,
    scrollable: scroll,
  );
  await tester.drag(scroll, const Offset(0, 2000));
  await tester.pumpAndSettle();
  final week = find.descendant(
    of: find.byKey(const Key('report.period')),
    matching: find.text('7D'),
  );
  // Fail here, not later, if anything still covers the switch.
  expect(week.hitTestable(), findsOneWidget);
  await tester.tap(week);
  await _loaded(tester);
  await _type(tester, name, '');
  await tapKey(tester, 'report.share');
  await _until(tester, () => sharer.shared.length == 2);
  expect(sharer.shared.last.fileName, endsWith('-7d.pdf'));

  await tapKey(tester, 'page.back');
  expect(link, findsOneWidget);
  await endApp(tester);
}

/// Waits for a period switch to load: the page shows a spinner until the
/// readings are read, which on a phone takes real time.
Future<void> _loaded(WidgetTester tester) async {
  final dates = find.byKey(const Key('report.dates'));
  await _until(tester, () => dates.evaluate().isNotEmpty);
}

/// Scrolls [field] into view, since the page builds its rows lazily and a
/// small screen leaves it below the fold, then types [text] into it.
Future<void> _type(WidgetTester tester, Finder field, String text) async {
  await reveal(tester, field);
  await tester.ensureVisible(field);
  await tester.pumpAndSettle();
  await tester.enterText(field, text);
  await tester.pumpAndSettle();
}

/// Lets real async work (font loading, PDF layout) finish until [done].
Future<void> _until(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 200 && !done(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
}
