import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Runs before every test file in `test/`.
///
/// Flutter's default test font draws every glyph as a box, which makes
/// goldens useless for reviewing design. We load Roboto from the Flutter
/// SDK under the families the app uses, so goldens show real text.
/// Anti-aliasing still differs slightly between Linux and macOS: Linux CI
/// is the source of truth. Regenerate with:
///   flutter test --update-goldens --tags golden
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  await _loadSdkFonts();
  await testMain();
}

const _families = ['CupertinoSystemText', 'CupertinoSystemDisplay', 'Roboto'];

Future<void> _loadSdkFonts() async {
  final root = Platform.environment['FLUTTER_ROOT'] ?? _sdkFromExecutable();
  if (root == null) return;
  final dir = Directory('$root/bin/cache/artifacts/material_fonts');
  if (!dir.existsSync()) return;
  final files = dir
      .listSync()
      .whereType<File>()
      .where(
        (f) =>
            RegExp(r'Roboto-(Light|Regular|Medium|Bold)\.ttf$')
                .hasMatch(f.path),
      )
      .toList();
  for (final family in _families) {
    final loader = FontLoader(family);
    for (final f in files) {
      final bytes = f.readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }
}

/// `flutter_tester` lives in `SDK/bin/cache/artifacts/engine/PLATFORM/`.
String? _sdkFromExecutable() {
  final exe = Platform.resolvedExecutable;
  final i = exe.indexOf('/bin/cache/');
  return i < 0 ? null : exe.substring(0, i);
}
