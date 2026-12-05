import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:steady_core/steady_core.dart';
import 'package:steady_features/steady_features.dart';

import '../../integration_test/flows/e2e_dependencies.dart';
import '../helpers/fakes.dart';
import '../helpers/pump_app.dart';

final class FailingSharer implements ReportSharer {
  @override
  Future<void> share(
    List<int> bytes, {
    required String fileName,
    required String subject,
  }) => Future.error(StateError('no share sheet'));
}

void main() {
  Future<void> openInsights(
    WidgetTester tester, {
    AppSettings settings = onboarded,
    ReportSharer? sharer,
  }) async {
    await usePhoneSurface(tester);
    await tester.pumpSteadyApp(
      dependencies: fakeDependencies(settings: settings, sharer: sharer),
    );
    await tester.tap(find.text('Insights'));
    await tester.pumpAndSettle();
  }

  testWidgets('shows the 14-day figures from the sample data', (tester) async {
    await openInsights(tester);
    expect(find.text('in range 70 to 180 mg/dL'), findsOneWidget);
    expect(find.text('AVERAGE'), findsOneWidget);
    expect(find.text('GMI'), findsOneWidget);
    expect(find.text('VARIABILITY'), findsOneWidget);
    expect(find.text('SENSOR DATA'), findsOneWidget);
    expect(find.byKey(const Key('insights.early')), findsNothing);
    expect(find.byKey(const Key('insights.agp')), findsOneWidget);
    await tester.unmountApp();
  });

  testWidgets('the legend keys each share to its part of the bar', (
    tester,
  ) async {
    await openInsights(tester);
    final left = <double>[];
    for (final band in ['veryLow', 'low', 'high', 'veryHigh']) {
      final f = find.byKey(Key('insights.legend.$band'));
      expect(f, findsOneWidget, reason: band);
      left.add(tester.getTopLeft(f).dx);
    }
    // Below the range on the left half, above it on the right half.
    final mid = tester.getCenter(find.byKey(const Key('insights.tir'))).dx;
    expect(left[0], lessThan(mid));
    expect(left[1], lessThan(mid));
    expect(left[2], greaterThan(mid));
    expect(left[3], greaterThan(mid));
    await tester.unmountApp();
  });

  testWidgets('patterns come before the typical day and overnight', (
    tester,
  ) async {
    await useTallSurface(tester);
    await tester.pumpSteadyApp(
      dependencies: fakeDependencies(settings: onboarded),
    );
    await tester.tap(find.text('Insights'));
    await tester.pumpAndSettle();
    double y(String text) => tester.getTopLeft(find.text(text)).dy;
    expect(y('PATTERNS'), lessThan(y('YOUR TYPICAL DAY')));
    expect(y('YOUR TYPICAL DAY'), lessThan(y('OVERNIGHT')));
    await tester.unmountApp();
  });

  testWidgets('7 days shows the early-estimate label', (tester) async {
    await openInsights(tester);
    await tester.tap(find.text('7D'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('insights.early')), findsOneWidget);
    expect(find.textContaining('Early estimate'), findsOneWidget);
    await tester.unmountApp();
  });

  testWidgets('every number opens its "What is this?" sheet', (tester) async {
    await openInsights(tester);
    for (final (key, title) in [
      ('insights.tir', 'Time in range'),
      ('insights.metric.average', 'Average glucose'),
      ('insights.metric.gmi', 'GMI, glucose management indicator'),
      ('insights.metric.variability', 'Variability (CV)'),
      ('insights.metric.wear', 'Sensor data'),
    ]) {
      await tester.tapKey(key);
      final sheet = find.byKey(const Key('insights.info'));
      expect(sheet, findsOneWidget, reason: key);
      expect(
        find.descendant(of: sheet, matching: find.text(title)),
        findsOneWidget,
        reason: key,
      );
      await tester.tapKey('insights.info.done');
      expect(sheet, findsNothing);
    }
    await tester.unmountApp();
  });

  testWidgets('without readings it says so', (tester) async {
    await openInsights(
      tester,
      settings: const AppSettings(
        disclaimerAccepted: true,
        onboardingComplete: true,
      ),
    );
    expect(find.byKey(const Key('insights.empty')), findsOneWidget);
    expect(
      find.text('No sensor readings in the last 14 days.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('insights.weekly')), findsOneWidget);
    await tester.unmountApp();
  });

  testWidgets('pattern rows and overnight come from the data', (tester) async {
    await openInsights(tester);
    final overnight = find.byKey(const Key('insights.overnight'));
    await tester.ensureVisible(overnight);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('From 12:00 AM to 6:00 AM, over 14 nights'),
      findsOneWidget,
    );
    await tester.unmountApp();
  });

  group('weekly summary', () {
    // The link sits near the end of the page, past the lazily built rows.
    Future<void> openWeekly(WidgetTester tester) async {
      await tester.scrollUntilVisible(
        find.byKey(const Key('insights.weekly')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tapKey('insights.weekly');
    }

    testWidgets('pager stops at this week', (tester) async {
      await openInsights(tester);
      await openWeekly(tester);
      expect(find.text('Last week'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Next week'));
      await tester.pumpAndSettle();
      expect(find.text('This week'), findsOneWidget);
      // Disabled now: tapping again stays on this week.
      await tester.tap(find.bySemanticsLabel('Next week'));
      await tester.pumpAndSettle();
      expect(find.text('This week'), findsOneWidget);
      await tester.unmountApp();
    });

    testWidgets('share hands a PDF to the sheet', (tester) async {
      final sharer = RecordingSharer();
      await openInsights(tester, sharer: sharer);
      await openWeekly(tester);
      await tester.tapKey('weekly.share');
      expect(sharer.shared.single.fileName, 'steady-report-2026-11-23-7d.pdf');
      await tester.unmountApp();
    });

    testWidgets('a failed share shows a banner', (tester) async {
      await openInsights(tester, sharer: FailingSharer());
      await openWeekly(tester);
      await tester.tapKey('weekly.share');
      expect(find.text('The PDF could not be shared.'), findsOneWidget);
      await tester.unmountApp();
    });
  });
}
