import 'dart:io';

import 'package:shipped_packages/shipped_packages.dart';

const _output = 'app/lib/app/shipped_packages.g.dart';

/// Usage, from the repo root after `flutter pub get`:
///   dart run shipped_packages          writes app/lib/app/shipped_packages.g.dart
///   dart run shipped_packages --check  fails if that file is out of date
void main(List<String> args) {
  final check = args.contains('--check');
  final root = Directory.current.absolute.path.replaceAll('\\', '/');
  final configPath = '$root/.dart_tool/package_config.json';
  final config = File(configPath);
  if (!config.existsSync()) {
    stderr.writeln('shipped_packages: run `flutter pub get` first.');
    exitCode = 1;
    return;
  }
  final packages = readPackageConfig(config.readAsStringSync(), configPath);
  String? read(String path) {
    final f = File(path);
    return f.existsSync() ? f.readAsStringSync() : null;
  }

  final shipped = {
    for (final p in platforms)
      p: shippedPackages(
        entry: '$root/app/lib/main.dart',
        packages: packages,
        platform: p,
        read: read,
      ),
  };
  final text = render(
    shipped: shipped,
    resolved: {for (final p in packages) p.name},
  );
  final out = File('$root/$_output');
  if (check) {
    if (!out.existsSync() || out.readAsStringSync() != text) {
      stderr.writeln(
        'shipped_packages: $_output is out of date. '
        'Run `dart run shipped_packages` and commit it.',
      );
      exitCode = 1;
      return;
    }
    stdout.writeln('shipped_packages: $_output is up to date.');
    return;
  }
  out.writeAsStringSync(text);
  stdout.writeln(
    'shipped_packages: wrote $_output '
    '(${[for (final p in platforms) '$p ${shipped[p]!.length}'].join(', ')}).',
  );
}
