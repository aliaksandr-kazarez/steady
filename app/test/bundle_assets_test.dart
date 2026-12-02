import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:steady/app/content.dart';

/// Assets must sit inside a package to reach the device bundle. A path
/// that climbs out of the app folder (`../content/...`) loads under
/// `flutter test` but is missing on Android and iOS.
void main() {
  test('app assets stay inside the app folder', () {
    final pubspec = File('pubspec.yaml').readAsLinesSync();
    final assets = pubspec
        .map((l) => l.trim())
        .where((l) => l.startsWith('- ') && l.contains('..'));
    expect(assets, isEmpty);
  });

  test('the Learn content loads from its package asset', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    expect(snacksAsset, startsWith('packages/steady_content/'));
    final json = await rootBundle.loadString(snacksAsset);
    expect(json, contains('"snacks"'));
  });
}
