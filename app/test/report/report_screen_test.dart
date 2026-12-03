import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:steady_core/steady_core.dart';
import 'package:steady_features/steady_features.dart';

import '../../integration_test/flows/e2e_dependencies.dart';
import '../helpers/fakes.dart';
import '../helpers/pump_app.dart';
import '../insights/insights_screen_test.dart' show FailingSharer;

void main() {
  Future<void> openReport(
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

  testWidgets('shows 14 days of figures and switches period', (tester) async {
    await openReport(tester);
    expect(find.text('Share report'), findsWidgets);
    expect(find.textContaining('14 days: '), findsOneWidget);
    expect(find.text('Time in range'), findsOneWidget);
    expect(find.text('GMI'), findsOneWidget);
    expect(find.text('Sensor active'), findsOneWidget);
    await tester.tap(find.text('7D'));
    await tester.pumpAndSettle();
    expect(find.textContaining('7 days: '), findsOneWidget);
    await tester.unmountApp();
  });

  testWidgets('shares a PDF with the typed name', (tester) async {
    final sharer = RecordingSharer();
    await openReport(tester, sharer: sharer);
    await tester.enterText(find.byKey(const Key('report.name')), 'Jordan');
    await tester.pumpAndSettle();
    await tester.tapKey('report.share');
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    final shared = sharer.shared.single;
    expect(shared.fileName, endsWith('-14d.pdf'));
    expect(shared.subject, startsWith('Steady glucose report, '));
    expect(String.fromCharCodes(shared.bytes.take(5)), '%PDF-');
    await tester.unmountApp();
  });

  testWidgets('a failed share shows a banner', (tester) async {
    await openReport(tester, sharer: FailingSharer());
    await tester.tapKey('report.share');
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(find.text('The PDF could not be shared.'), findsOneWidget);
    await tester.unmountApp();
  });

  testWidgets('without readings there is nothing to share', (tester) async {
    final sharer = RecordingSharer();
    await openReport(
      tester,
      settings: const AppSettings(
        disclaimerAccepted: true,
        onboardingComplete: true,
      ),
      sharer: sharer,
    );
    expect(find.byKey(const Key('report.empty')), findsOneWidget);
    await tester.tapKey('report.share');
    expect(sharer.shared, isEmpty);
    await tester.unmountApp();
  });
}
