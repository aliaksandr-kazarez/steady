import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:steady/app/content.dart' show UrlOpener;
import 'package:steady/app/licenses.dart';
import 'package:steady/app/links.dart';
import 'package:steady_features/steady_features.dart';
import 'package:steady_ui/steady_ui.dart' show LicenseLabel;

import 'helpers/fakes.dart';
import 'helpers/pump_app.dart';

void main() {
  Future<void> openPage(
    WidgetTester tester, {
    LicenseLoader? licenses,
    UrlOpener? openUrl,
  }) async {
    await useTallSurface(tester);
    await tester.pumpSteadyApp(
      dependencies: fakeDependencies(
        settings: onboarded,
        licenses: licenses,
        openUrl: openUrl,
      ),
    );
    await tester.tapKey('tab.settings');
    await tester.tapKey('settings.opensource');
  }

  testWidgets('Settings shows the label and every component', (tester) async {
    final opened = <Uri>[];
    await openPage(
      tester,
      openUrl: (u) async {
        opened.add(u);
        return true;
      },
    );
    final label = tester.widget<LicenseLabel>(
      find.byKey(const Key('opensource.label')),
    );
    // The sample: 8 components, 4 kinds of license.
    expect(label.summary, '8 components · 4 licenses');
    expect(label.rows.map((r) => (r.name, r.count, r.share)), [
      ('BSD 3-Clause', '4', '50%'),
      ('MIT', '2', '25%'),
      ('Apache 2.0', '1', '13%'),
      ('Public domain', '1', '13%'),
    ]);
    for (final name in ['abseil-cpp', 'bloc', 'go_router', 'sqlite3']) {
      expect(find.byKey(Key('opensource.package.$name')), findsOneWidget);
    }
    await tester.tapKey('opensource.steady');
    expect(opened, [SteadyLinks.source]);

    await tester.tapKey('opensource.package.bloc');
    expect(find.text('MIT'), findsOneWidget);
    expect(find.textContaining('Permission is hereby granted'), findsOneWidget);
    await tester.unmountApp();
  });

  testWidgets('a registry that cannot be read says so', (tester) async {
    await openPage(tester, licenses: () async => throw StateError('no'));
    expect(find.byKey(const Key('opensource.failed')), findsOneWidget);
    expect(find.byKey(const Key('opensource.label')), findsNothing);
    await tester.unmountApp();
  });

  testWidgets('registryLicenses reads every notice with its packages', (
    tester,
  ) async {
    LicenseRegistry.addLicense(
      () => Stream.value(
        const LicenseEntryWithLineBreaks(['steady_test_pkg'], 'Line one.'),
      ),
    );
    final notices = await tester.runAsync(registryLicenses);
    final mine = notices!.where((n) => n.packages.contains('steady_test_pkg'));
    expect(mine.single.text, 'Line one.');
  });
}
