import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:source_librelinkup/source_librelinkup.dart';
import 'package:source_librelinkup/testing.dart';
import 'package:steady/app/dependencies.dart';
import 'package:steady_core/steady_core.dart';
import 'package:steady_core/testing.dart';

import 'e2e_dependencies.dart';
import 'flow_helpers.dart';

/// A test build: Settings > Test build > Feature flags turns LibreLinkUp
/// off, the screen says to reopen Steady, and after a relaunch with the
/// saved switch the source list no longer offers LibreLinkUp. Reset brings
/// it back. A store build has no Test build section at all.
///
/// Shared by `test/e2e/` and `integration_test/`.
Future<void> switchFeatureFlags(WidgetTester tester) async {
  const settings = AppSettings(
    disclaimerAccepted: true,
    onboardingComplete: true,
  );
  final clock = FakeClock(e2eNow);
  final libreLinkUp = libreLinkUpOption(
    LibreLinkUpSource(
      client: FakeLibreLinkUpServer(
        clock: clock.call,
        email: 'follower@example.com',
        password: 'pw',
      ).client,
      clock: clock.call,
      store: InMemorySecretStore(),
      pollEvery: const Duration(days: 1),
    ),
  );
  // The phone's saved switches survive the relaunches below.
  final store = KeyValueFeatureFlagStore(InMemorySecretStore());

  Future<void> launch(BuildProfile profile) async {
    final flags = FeatureFlags(profile: profile, overrides: await store.read());
    await startApp(
      tester,
      e2eDependencies(
        clock: clock,
        settings: settings,
        flags: flags,
        flagStore: store,
        extraSources: [if (offerLibreLinkUp(flags, null)) libreLinkUp],
      ),
    );
    await tapKey(tester, 'tab.settings');
  }

  // A test build offers LibreLinkUp by default.
  await launch(BuildProfile.test);
  await tapKey(tester, 'settings.source');
  expect(find.byKey(const Key('source.librelinkup')), findsOneWidget);
  await tapKey(tester, 'page.back');

  await tapKey(tester, 'settings.flags');
  expect(find.text('Feature flags'), findsWidgets);
  expect(find.text('LibreLinkUp'), findsOneWidget);
  expect(find.textContaining('next time Steady opens'), findsOneWidget);
  await tapKey(tester, 'flags.librelinkup');
  expect(find.textContaining('Reopen Steady to apply'), findsOneWidget);
  expect(await store.read(), {'librelinkup': false});
  await endApp(tester);

  // Reopened: the switch applies.
  await launch(BuildProfile.test);
  await tapKey(tester, 'settings.source');
  expect(find.byKey(const Key('source.librelinkup')), findsNothing);
  await tapKey(tester, 'page.back');
  await tapKey(tester, 'settings.flags');
  await tapKey(tester, 'flags.reset');
  expect(await store.read(), isEmpty);
  await endApp(tester);

  // A store build: no Test build section, store defaults (overrides ignored).
  await store.write('librelinkup', false);
  await launch(BuildProfile.store);
  await reveal(tester, find.byKey(const Key('settings.support')));
  expect(find.byKey(const Key('settings.support')), findsOneWidget);
  expect(find.byKey(const Key('settings.flags')), findsNothing);
  expect(find.byKey(const Key('settings.diagnostics')), findsNothing);
  expect(find.text('Developer'), findsNothing);
  await tapKey(tester, 'settings.source');
  expect(find.byKey(const Key('source.librelinkup')), findsOneWidget);
  await endApp(tester);
}
