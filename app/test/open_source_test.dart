import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:steady/app/content.dart' show UrlOpener;
import 'package:steady/app/licenses.dart';
import 'package:steady/app/links.dart';
import 'package:steady_features/steady_features.dart';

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

  List<String> listed(WidgetTester tester, String list) => [
    for (final w in tester.widgetList(
      find.descendant(
        of: find.byKey(Key(list)),
        matching: find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith(
                'opensource.package.',
              ),
        ),
      ),
    ))
      (w.key! as ValueKey<String>).value.substring(
        'opensource.package.'.length,
      ),
  ];

  testWidgets('a plain list of the packages the app ships', (tester) async {
    final opened = <Uri>[];
    await openPage(
      tester,
      openUrl: (u) async {
        opened.add(u);
        return true;
      },
    );
    // A to Z; the test tool in the sample is left out, and the engine's
    // libraries are one level down.
    expect(listed(tester, 'opensource.list'), [
      'bloc',
      'flutter',
      'flutter_bloc',
      'go_router',
      'sqlite3',
    ]);
    expect(find.text('mocktail'), findsNothing);
    await tester.tapKey('opensource.steady');
    expect(opened, [SteadyLinks.source]);

    await tester.tapKey('opensource.package.bloc');
    expect(find.text('MIT'), findsOneWidget);
    expect(find.textContaining('Permission is hereby granted'), findsOneWidget);
    await tester.unmountApp();
  });

  testWidgets('the engine lists its libraries, each license once', (
    tester,
  ) async {
    await openPage(tester);
    expect(find.text('2 libraries'), findsOneWidget);
    await tester.tapKey('opensource.engine');
    expect(listed(tester, 'opensource.engineList'), ['abseil-cpp', 'skia']);
    await tester.tapKey('opensource.package.skia');
    // Two notices with the same terms: one box, both copyright lines.
    expect(find.byKey(const Key('opensource.license.0')), findsOneWidget);
    expect(find.byKey(const Key('opensource.license.1')), findsNothing);
    expect(find.textContaining('Redistribution and use'), findsOneWidget);
    expect(find.textContaining('Copyright 2011 Google Inc.'), findsOneWidget);
    expect(
      find.textContaining('Copyright 2014 The Flutter Authors'),
      findsOneWidget,
    );
    await tester.unmountApp();
  });

  testWidgets('shippedSoftware picks the platform build', (tester) async {
    final ios = shippedSoftware(TargetPlatform.iOS);
    final android = shippedSoftware(TargetPlatform.android);
    expect(ios.packages, contains('url_launcher_ios'));
    expect(ios.packages, isNot(contains('url_launcher_android')));
    expect(android.packages, contains('url_launcher_android'));
    for (final tool in ['test', 'mocktail', 'bloc_test', 'flutter_test']) {
      expect(ios.packages, isNot(contains(tool)));
      expect(ios.resolved, contains(tool));
    }
  });

  testWidgets('a registry that cannot be read says so', (tester) async {
    await openPage(tester, licenses: () async => throw StateError('no'));
    expect(find.byKey(const Key('opensource.failed')), findsOneWidget);
    expect(find.byKey(const Key('opensource.list')), findsNothing);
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
