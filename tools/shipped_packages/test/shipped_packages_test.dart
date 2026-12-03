import 'package:shipped_packages/shipped_packages.dart';
import 'package:test/test.dart';

void main() {
  group('directivesOf', () {
    test('reads imports, exports and parts, not comments', () {
      expect(
        directivesOf('''
import 'package:a/a.dart';
export "src/b.dart" show B;
part 'c.g.dart';
part of 'd.dart';
// import 'package:commented/out.dart';
/* import 'package:blocked/out.dart'; */
/// See `import 'package:doc/x.dart'`.
import 'dart:io';
'''),
        ['package:a/a.dart', 'src/b.dart', 'c.g.dart', 'dart:io'],
      );
    });

    test('a conditional import takes the native branch', () {
      expect(
        directivesOf('''
import 'stub.dart'
    if (dart.library.js_interop) 'web.dart'
    if (dart.library.io) 'io.dart';
import 'native.dart' if (dart.library.html) 'html.dart';
'''),
        ['io.dart', 'native.dart'],
      );
    });

    test('an unknown condition keeps every branch', () {
      expect(directivesOf("import 'a.dart' if (my.flag) 'b.dart';"), [
        'b.dart',
        'a.dart',
      ]);
    });
  });

  group('shippedPackages', () {
    final packages = <ResolvedPackage>[
      (name: 'app', root: '/w/app', lib: '/w/app/lib'),
      (name: 'used', root: '/p/used', lib: '/p/used/lib'),
      (name: 'deep', root: '/p/deep', lib: '/p/deep/lib'),
      (name: 'plugin', root: '/p/plugin', lib: '/p/plugin/lib'),
      (name: 'plugin_ios', root: '/p/plugin_ios', lib: '/p/plugin_ios/lib'),
      (name: 'plugin_android', root: '/p/pa', lib: '/p/pa/lib'),
      (name: 'ios_dep', root: '/p/ios_dep', lib: '/p/ios_dep/lib'),
      (name: 'test', root: '/p/test', lib: '/p/test/lib'),
      (name: 'web_only', root: '/p/web_only', lib: '/p/web_only/lib'),
      (name: 'unused', root: '/p/unused', lib: '/p/unused/lib'),
    ];
    final files = {
      '/w/app/lib/main.dart': '''
import 'package:used/used.dart';
import 'src/screen.dart';
import 'package:plugin/plugin.dart';
''',
      '/w/app/lib/src/screen.dart':
          "import 'package:web_only/x.dart' "
          "if (dart.library.io) '../io.dart';",
      '/w/app/lib/io.dart': '',
      '/p/used/lib/used.dart': "export 'src/inner.dart';",
      '/p/used/lib/src/inner.dart': "import 'package:deep/deep.dart';",
      '/p/used/lib/testing.dart': "import 'package:test/test.dart';",
      '/p/deep/lib/deep.dart': '',
      '/p/plugin/lib/plugin.dart': '',
      '/p/plugin/pubspec.yaml': '''
name: plugin
flutter:
  plugin:
    platforms:
      ios:
        default_package: plugin_ios
      android:
        default_package: plugin_android
''',
      '/p/plugin_ios/lib/plugin_ios.dart': "import 'package:ios_dep/a.dart';",
      '/p/ios_dep/lib/a.dart': '',
    };

    Set<String> run(String platform) => shippedPackages(
      entry: '/w/app/lib/main.dart',
      packages: packages,
      platform: platform,
      read: (p) => files[p],
    );

    test('follows imports, exports and plugin implementations', () {
      expect(run('ios'), {
        'sky_engine',
        'app',
        'used',
        'deep',
        'plugin',
        'plugin_ios',
        'ios_dep',
      });
    });

    test('each platform gets its own implementation', () {
      expect(run('android'), containsAll(['plugin', 'plugin_android']));
      expect(run('android'), isNot(contains('plugin_ios')));
    });

    test('leaves out tools, web-only code and unused libraries', () {
      final shipped = run('ios');
      for (final name in ['test', 'web_only', 'unused']) {
        expect(shipped, isNot(contains(name)));
      }
    });
  });

  test('readPackageConfig resolves relative and absolute roots', () {
    final packages = readPackageConfig('''
{"configVersion": 2, "packages": [
  {"name": "a", "rootUri": "file:///cache/a-1.0", "packageUri": "lib/"},
  {"name": "app", "rootUri": "../app", "packageUri": "lib/"}
]}
''', '/w/.dart_tool/package_config.json');
    expect(packages, [
      (name: 'a', root: '/cache/a-1.0', lib: '/cache/a-1.0/lib'),
      (name: 'app', root: '/w/app', lib: '/w/app/lib'),
    ]);
  });

  test('render is sorted and stable', () {
    final text = render(
      shipped: {
        'ios': {'b', 'a'},
        'android': {'a'},
      },
      resolved: {'z', 'a', 'b'},
    );
    expect(text.indexOf("'android'"), lessThan(text.indexOf("'ios'")));
    expect(text, contains("    'a',\n    'b',\n"));
    expect(text, contains("const resolvedPackages = <String>{\n  'a',"));
  });
}
