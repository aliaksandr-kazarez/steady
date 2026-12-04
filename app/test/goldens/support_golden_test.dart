@Tags(['golden'])
library;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:steady_core/steady_core.dart';
import 'package:steady_features/steady_features.dart';

import '../../integration_test/flows/e2e_dependencies.dart';
import '../../integration_test/flows/flow_helpers.dart';
import '../helpers/fakes.dart';
import '../helpers/pump_app.dart';

/// Send feedback and Report an issue: each screen state.
void main() {
  const onboarded = AppSettings(
    activeSource: SourceId.demo,
    disclaimerAccepted: true,
    onboardingComplete: true,
  );

  Future<void> shot(WidgetTester tester, String name) => expectLater(
    find.byType(CupertinoApp),
    matchesGoldenFile('support/$name.png'),
  );

  Future<void> open(
    WidgetTester tester,
    String row, {
    Brightness brightness = Brightness.dark,
    double textScale = 1,
    MailOutcome outcome = MailOutcome.sent,
  }) async {
    await usePhoneSurface(tester);
    final deps = fakeDependencies(
      settings: onboarded,
      mailer: RecordingMailer(outcome: outcome),
    );
    deps.log
      ..add('storage', 'opened db')
      ..add('sync', 'Sample data: 288 new readings')
      ..add('source', 'Sample data connected');
    await tester.pumpSteadyApp(
      dependencies: deps,
      brightness: brightness,
      textScale: textScale,
    );
    await tester.tapKey('tab.settings');
    await reveal(tester, find.byKey(Key(row)));
    await tester.tapKey(row);
  }

  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('support.message')),
        matching: find.byType(EditableText),
      ),
      text,
    );
    await tester.pumpAndSettle();
    // Close the keyboard focus so the caret does not blink into the shot.
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
  }

  for (final (name, b, scale) in [
    ('feedback', Brightness.dark, 1.0),
    ('feedback_light', Brightness.light, 1.0),
    ('feedback_large', Brightness.dark, 1.6),
  ]) {
    testWidgets(name, (tester) async {
      await open(tester, 'settings.feedback', brightness: b, textScale: scale);
      await shot(tester, name);
      await tester.unmountApp();
    });
  }

  testWidgets('issue, written, log on', (tester) async {
    await open(tester, 'settings.issue');
    await type(tester, 'The chart stays empty after I open the app.');
    await tester.tapKey('support.log');
    await shot(tester, 'issue_filled');
    await tester.unmountApp();
  });

  testWidgets('sent', (tester) async {
    await open(tester, 'settings.feedback');
    await type(tester, 'Love the week view.');
    await tester.tapKey('support.send');
    await shot(tester, 'sent');
    await tester.unmountApp();
  });

  testWidgets('no mail app: share instead', (tester) async {
    await open(tester, 'settings.issue', outcome: MailOutcome.unavailable);
    await type(tester, 'Sync stopped.');
    await tester.tapKey('support.send');
    await tester.ensureVisible(find.byKey(const Key('support.fallback')));
    await tester.pumpAndSettle();
    await shot(tester, 'fallback');
    await tester.unmountApp();
  });

  testWidgets("what's included", (tester) async {
    await open(tester, 'settings.issue');
    await type(tester, 'Sync stopped.');
    await tester.tapKey('support.log');
    await tester.tapKey('support.settings');
    await tester.tapKey('support.preview');
    await shot(tester, 'preview');
    await tester.unmountApp();
  });

  testWidgets("what's included: message only", (tester) async {
    await open(tester, 'settings.feedback');
    await tester.tapKey('support.device');
    await tester.tapKey('support.preview');
    await shot(tester, 'preview_message_only');
    await tester.unmountApp();
  });
}
