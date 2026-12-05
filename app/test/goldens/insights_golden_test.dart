@Tags(['golden'])
library;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:steady_core/steady_core.dart';

import '../helpers/fakes.dart';
import '../helpers/pump_app.dart';

/// One golden per Insights and weekly summary state, in dark; the main
/// screen also in light and at 1.6x text.
void main() {
  Future<void> shot(WidgetTester tester, String name) async {
    await expectLater(
      find.byType(CupertinoApp),
      matchesGoldenFile('insights/$name.png'),
    );
  }

  Future<void> open(
    WidgetTester tester, {
    AppSettings settings = onboarded,
    Brightness brightness = Brightness.dark,
    double textScale = 1,
  }) async {
    await usePhoneSurface(tester);
    await tester.pumpSteadyApp(
      dependencies: fakeDependencies(settings: settings),
      brightness: brightness,
      textScale: textScale,
    );
    await tester.tap(find.text('Insights'));
    await tester.pumpAndSettle();
  }

  Future<void> scrollToEnd(WidgetTester tester) async {
    await tester.scrollUntilVisible(
      find.byKey(const Key('insights.weekly')),
      300,
      scrollable: find
          .ancestor(
            of: find.byKey(const Key('insights.period')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.drag(
      find.byKey(const Key('insights.weekly')),
      const Offset(0, -600),
    );
    await tester.pumpAndSettle();
  }

  for (final (name, b, scale) in [
    ('insights_dark', Brightness.dark, 1.0),
    ('insights_light', Brightness.light, 1.0),
    ('insights_large', Brightness.dark, 1.6),
  ]) {
    testWidgets(name, (tester) async {
      await open(tester, brightness: b, textScale: scale);
      await shot(tester, name);
      await tester.unmountApp();
    });
  }

  testWidgets('insights lower half', (tester) async {
    await open(tester);
    await scrollToEnd(tester);
    await shot(tester, 'insights_patterns');
    await tester.unmountApp();
  });

  testWidgets('90 days, early estimate', (tester) async {
    await open(tester);
    await tester.tap(find.text('90D'));
    await tester.pumpAndSettle();
    await shot(tester, 'insights_90d_early');
    await tester.unmountApp();
  });

  testWidgets('mmol/L', (tester) async {
    await open(
      tester,
      settings: const AppSettings(
        activeSource: SourceId.demo,
        disclaimerAccepted: true,
        onboardingComplete: true,
        unit: GlucoseUnit.mmol,
      ),
    );
    await shot(tester, 'insights_mmol');
    await tester.unmountApp();
  });

  testWidgets('no data', (tester) async {
    await open(
      tester,
      settings: const AppSettings(
        disclaimerAccepted: true,
        onboardingComplete: true,
      ),
    );
    await shot(tester, 'insights_empty');
    await tester.unmountApp();
  });

  testWidgets('what is GMI', (tester) async {
    await open(tester);
    await tester.tapKey('insights.metric.gmi');
    await shot(tester, 'insights_info_gmi');
    await tester.unmountApp();
  });

  testWidgets('weekly summary, last week and this week', (tester) async {
    await open(tester);
    await scrollToEnd(tester);
    await tester.tapKey('insights.weekly');
    await shot(tester, 'weekly_last_week');
    await tester.tap(find.bySemanticsLabel('Next week'));
    await tester.pumpAndSettle();
    await shot(tester, 'weekly_this_week');
    await tester.unmountApp();
  });

  testWidgets('weekly summary, light', (tester) async {
    await open(tester, brightness: Brightness.light);
    await scrollToEnd(tester);
    await tester.tapKey('insights.weekly');
    await shot(tester, 'weekly_light');
    await tester.unmountApp();
  });

  Future<void> openReport(WidgetTester tester) async {
    await tester.scrollUntilVisible(
      find.byKey(const Key('insights.report')),
      300,
      scrollable: find
          .ancestor(
            of: find.byKey(const Key('insights.period')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tapKey('insights.report');
  }

  for (final (name, b) in [
    ('report_dark', Brightness.dark),
    ('report_light', Brightness.light),
  ]) {
    testWidgets('share report, $name', (tester) async {
      await open(tester, brightness: b);
      await openReport(tester);
      await shot(tester, name);
      await tester.unmountApp();
    });
  }

  testWidgets('share report, no data', (tester) async {
    await open(
      tester,
      settings: const AppSettings(
        disclaimerAccepted: true,
        onboardingComplete: true,
      ),
    );
    await openReport(tester);
    await shot(tester, 'report_empty');
    await tester.unmountApp();
  });
}
