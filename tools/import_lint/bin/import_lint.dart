import 'dart:io';

import 'package:import_lint/import_lint.dart';

/// Usage: dart run import_lint [repo-root]
void main(List<String> args) {
  final root = Directory(args.isEmpty ? '.' : args.first).absolute;
  final violations = <Violation>[];
  var files = 0;
  for (final dir in ['app', 'packages']) {
    final d = Directory('${root.path}/$dir');
    if (!d.existsSync()) continue;
    for (final f in d.listSync(recursive: true).whereType<File>()) {
      final rel = f.path.substring(root.path.length + 1).replaceAll('\\', '/');
      if (!rel.endsWith('.dart') ||
          rel.contains('/.dart_tool/') ||
          rel.contains('/build/')) {
        continue;
      }
      files++;
      violations.addAll(checkFile(rel, f.readAsStringSync(), _packageOf(f)));
    }
  }
  if (violations.isEmpty) {
    stdout.writeln('import_lint: $files files, no boundary violations.');
    return;
  }
  violations.forEach(stderr.writeln);
  stderr.writeln('import_lint: ${violations.length} violation(s).');
  exitCode = 1;
}

final _cache = <String, String>{};

/// Name from the nearest pubspec.yaml above [file].
String _packageOf(File file) {
  var dir = file.parent;
  while (true) {
    final cached = _cache[dir.path];
    if (cached != null) return cached;
    final pubspec = File('${dir.path}/pubspec.yaml');
    if (pubspec.existsSync()) {
      final name =
          RegExp(
            r'^name:\s*(\S+)',
            multiLine: true,
          ).firstMatch(pubspec.readAsStringSync())?.group(1) ??
          '';
      return _cache[dir.path] = name;
    }
    if (dir.parent.path == dir.path) return '';
    dir = dir.parent;
  }
}
