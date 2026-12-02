import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:steady_core/steady_core.dart';
import 'package:steady_features/steady_features.dart' show RangeCopy;

import 'e2e_dependencies.dart';
import 'flow_helpers.dart';

/// An onboarded person picks the Tight range, sees its source, and finds
/// Insights following it; then edits a limit into a Custom range and goes
/// back to Standard.
Future<void> chooseTargetRange(WidgetTester tester) async {
  final deps = e2eDependencies(
    settings: const AppSettings(
      activeSource: SourceId.demo,
      disclaimerAccepted: true,
      onboardingComplete: true,
    ),
  );
  await startApp(tester, deps);

  await tapKey(tester, 'tab.insights');
  await reveal(tester, find.byKey(const Key('insights.goal')));
  expect(find.text('in range 70 to 180 mg/dL'), findsOneWidget);
  expect(find.text('Published goal for this range: over 70%'), findsOneWidget);

  await tapKey(tester, 'tab.settings');
  expect(find.text('Standard'), findsOneWidget);
  await tapKey(tester, 'settings.range');
  expect(find.byKey(const Key('range.goals')), findsOneWidget);
  await tapKey(tester, 'range.preset.tight');
  expect(find.byKey(const Key('range.goals')), findsNothing);
  await reveal(tester, find.byKey(const Key('range.source')));
  expect(find.textContaining('Shah et al.'), findsOneWidget);
  // A preset's limits are its own: they are set by hand only in Custom.
  expect(find.byKey(const Key('range.limits')), findsNothing);
  // The (i) opens where the ranges come from, with links.
  await tapKey(tester, 'range.info');
  expect(find.text('Where these ranges come from'), findsOneWidget);
  await reveal(tester, find.byKey(Key('range.link.${RangeCopy.shahUrl}')));
  await tapKey(tester, 'page.back');
  await tapKey(tester, 'page.back');
  expect(find.text('70–140 mg/dL'), findsOneWidget);
  expect(find.text('Tight'), findsOneWidget);

  await tapKey(tester, 'tab.insights');
  await reveal(tester, find.text('in range 70 to 140 mg/dL'));
  expect(find.text('in range 70 to 140 mg/dL'), findsOneWidget);
  expect(find.byKey(const Key('insights.goal')), findsNothing);

  await tapKey(tester, 'tab.settings');
  await tapKey(tester, 'settings.range');
  await tapKey(tester, 'range.preset.custom');
  expect(find.byKey(const Key('range.limits')), findsOneWidget);
  final raise = find.bySemanticsLabel('Raise Very high');
  await reveal(tester, raise);
  await tester.ensureVisible(raise);
  await tester.pumpAndSettle();
  await tester.tap(raise);
  await tester.pumpAndSettle();
  final custom = await deps.settings.read();
  expect(custom.rangePreset, RangePreset.custom);
  expect(custom.targetRange, const TargetRange(high: 140, veryHigh: 260));

  await tapKey(tester, 'range.reset');
  final reset = await deps.settings.read();
  expect(reset.rangePreset, RangePreset.standard);
  expect(reset.targetRange, TargetRange.standard);
  await tapKey(tester, 'page.back');
  expect(find.text('70–180 mg/dL'), findsOneWidget);
  await endApp(tester);
}
