/// Works out which Dart packages are compiled into the app on a platform.
///
/// The build bundles a license notice for every package the workspace
/// resolves, test and build tools included. The open-source page should
/// list only what the app is made of, so this follows the app's imports
/// from `main.dart` the way the compiler does, adds the platform
/// implementation each plugin registers, and leaves out everything else:
/// dev dependencies, code a package only uses in its tests, and build
/// hooks.
library;

import 'package:yaml/yaml.dart';

/// The platforms the app ships on.
const platforms = ['android', 'ios'];

/// Reads a file, or null when there is none.
typedef ReadFile = String? Function(String path);

/// A resolved package: its name, root folder and `lib/` folder, as
/// absolute paths with forward slashes and no trailing slash.
typedef ResolvedPackage = ({String name, String root, String lib});

/// Every package in a `package_config.json`, resolved against [configPath].
List<ResolvedPackage> readPackageConfig(String json, String configPath) {
  final dir = Uri.file(configPath);
  final packages = <ResolvedPackage>[];
  final entries = _packagesJson(json);
  for (final e in entries) {
    var root = dir.resolve(e.rootUri);
    if (!root.path.endsWith('/')) root = root.replace(path: '${root.path}/');
    final lib = root.resolve(e.packageUri);
    packages.add((
      name: e.name,
      root: _trim(root.toFilePath(windows: false)),
      lib: _trim(lib.toFilePath(windows: false)),
    ));
  }
  return packages;
}

String _trim(String p) => p.endsWith('/') ? p.substring(0, p.length - 1) : p;

List<({String name, String rootUri, String packageUri})> _packagesJson(
  String json,
) {
  final doc = loadYaml(json) as YamlMap; // JSON is YAML.
  return [
    for (final p in (doc['packages'] as YamlList).cast<YamlMap>())
      (
        name: p['name'] as String,
        rootUri: p['rootUri'] as String,
        packageUri: (p['packageUri'] as String?) ?? 'lib/',
      ),
  ];
}

/// Conditions of a conditional import that hold on iOS and Android.
const _nativeTrue = {
  'dart.library.io',
  'dart.library.ffi',
  'dart.library.isolate',
  'dart.library.async',
  'dart.library.collection',
  'dart.library.convert',
  'dart.library.core',
  'dart.library.developer',
  'dart.library.math',
  'dart.library.typed_data',
  'dart.library.ui',
};

/// Conditions that never hold on iOS and Android (web only).
const _nativeFalse = {
  'dart.library.html',
  'dart.library.js',
  'dart.library.js_interop',
  'dart.library.js_util',
  'dart.library.ui_web',
  'dart.library.indexed_db',
  'dart.library.svg',
  'dart.library.web_audio',
  'dart.library.web_gl',
};

final _directive = RegExp(
  r'''^[ \t]*(?:import|export|part)\s+(['"])([^'"]+)\1((?:\s+if\s*\([^)]*\)\s*['"][^'"]+['"])*)''',
  multiLine: true,
);
final _condition = RegExp(
  r'''if\s*\(\s*([\w.]+)\s*(?:==\s*['"]([^'"]*)['"]\s*)?\)\s*['"]([^'"]+)['"]''',
);
final _blockComment = RegExp(r'/\*[\s\S]*?\*/');

/// The URIs a Dart file pulls in on iOS and Android: its imports, exports
/// and parts. A conditional import takes the branch native code takes;
/// a condition this does not know keeps every branch.
List<String> directivesOf(String source) {
  final code = source.replaceAll(_blockComment, '');
  final out = <String>[];
  for (final m in _directive.allMatches(code)) {
    final fallback = m.group(2)!;
    final conditions = [
      for (final c in _condition.allMatches(m.group(3)!))
        (name: c.group(1)!, value: c.group(2), uri: c.group(3)!),
    ];
    String? chosen;
    var unknown = false;
    for (final c in conditions) {
      final holds = switch (c.name) {
        final n when _nativeTrue.contains(n) =>
          c.value == null || c.value == 'true',
        final n when _nativeFalse.contains(n) => c.value == 'false',
        _ => null,
      };
      if (holds == null) {
        unknown = true;
        out.add(c.uri);
      } else if (holds) {
        chosen = c.uri;
        break;
      }
    }
    out.add(chosen ?? fallback);
    if (unknown && chosen != null) out.add(fallback);
  }
  return out;
}

/// The packages compiled into the app on [platform], A to Z.
///
/// [entry] is the absolute path of the app's `main.dart`; [packages] is
/// the resolved package config. Starts at [entry], follows every import,
/// export and part into other files and packages, then adds each plugin's
/// implementation for [platform] (`default_package` in its pubspec) and
/// follows that too. `sky_engine` (dart:ui) always ships.
Set<String> shippedPackages({
  required String entry,
  required List<ResolvedPackage> packages,
  required String platform,
  required ReadFile read,
}) {
  final byName = {for (final p in packages) p.name: p};
  // Longest root first, so a nested package wins over its parent folder.
  final byRoot = [...packages]
    ..sort((a, b) => b.root.length.compareTo(a.root.length));
  String? packageOf(String file) {
    for (final p in byRoot) {
      if (file.startsWith('${p.root}/')) return p.name;
    }
    return null;
  }

  final shipped = <String>{'sky_engine'};
  final seenFiles = <String>{};
  final seenPlugins = <String>{};
  final queue = <String>[entry];

  void walk() {
    while (queue.isNotEmpty) {
      final file = queue.removeLast();
      if (!seenFiles.add(file)) continue;
      final owner = packageOf(file);
      if (owner != null) shipped.add(owner);
      final source = read(file);
      if (source == null) continue; // Generated at build time; owner counts.
      final base = Uri.file(file);
      for (final uri in directivesOf(source)) {
        if (uri.startsWith('dart:')) continue;
        if (uri.startsWith('package:')) {
          final rest = uri.substring('package:'.length);
          final slash = rest.indexOf('/');
          if (slash < 0) continue;
          final pkg = byName[rest.substring(0, slash)];
          if (pkg == null) continue;
          shipped.add(pkg.name);
          queue.add('${pkg.lib}/${rest.substring(slash + 1)}');
        } else {
          queue.add(base.resolve(uri).toFilePath(windows: false));
        }
      }
    }
  }

  walk();
  // Plugins: each package that ships may name the package that
  // implements it on this platform. Repeat until nothing new turns up.
  var grew = true;
  while (grew) {
    grew = false;
    for (final name in [...shipped]) {
      if (!seenPlugins.add(name)) continue;
      final pkg = byName[name];
      if (pkg == null) continue;
      final impl = defaultPackageFor(
        read('${pkg.root}/pubspec.yaml'),
        platform,
      );
      final implPkg = impl == null ? null : byName[impl];
      if (implPkg == null || shipped.contains(implPkg.name)) continue;
      shipped.add(implPkg.name);
      grew = true;
      final main = '${implPkg.lib}/${implPkg.name}.dart';
      if (read(main) != null) queue.add(main);
      walk();
    }
  }
  return shipped;
}

/// The package a plugin's pubspec names as its implementation on
/// [platform], if any.
String? defaultPackageFor(String? pubspec, String platform) {
  if (pubspec == null) return null;
  final Object? doc;
  try {
    doc = loadYaml(pubspec);
  } on YamlException {
    return null;
  }
  Object? at(Object? node, String key) => node is YamlMap ? node[key] : null;
  final value = at(
    at(at(at(at(doc, 'flutter'), 'plugin'), 'platforms'), platform),
    'default_package',
  );
  return value is String ? value : null;
}

/// The generated Dart file the app reads.
String render({
  required Map<String, Set<String>> shipped,
  required Set<String> resolved,
}) {
  final b = StringBuffer()
    ..writeln('// GENERATED by tools/shipped_packages; do not edit.')
    ..writeln('// Update: dart run shipped_packages (from the repo root).')
    ..writeln()
    ..writeln('/// The Dart packages compiled into the app, by platform.')
    ..writeln('const shippedPackages = <String, Set<String>>{');
  for (final platform in shipped.keys.toList()..sort()) {
    b.writeln("  '$platform': {");
    for (final name in shipped[platform]!.toList()..sort()) {
      b.writeln("    '$name',");
    }
    b.writeln('  },');
  }
  b
    ..writeln('};')
    ..writeln()
    ..writeln('/// Every Dart package the workspace resolves, shipped or not')
    ..writeln('/// (tests, tools); the build bundles a notice for each.')
    ..writeln('const resolvedPackages = <String>{');
  for (final name in resolved.toList()..sort()) {
    b.writeln("  '$name',");
  }
  b.writeln('};');
  return b.toString();
}
