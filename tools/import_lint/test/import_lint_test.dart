import 'package:import_lint/import_lint.dart';
import 'package:test/test.dart';

void main() {
  test('steady_core may not import Flutter', () {
    final v = checkFile(
      'packages/steady_core/lib/a.dart',
      "import 'package:flutter/widgets.dart';",
      'steady_core',
    );
    expect(v, hasLength(1));
    expect(v.single.line, 1);
  });

  test('steady_features may use steady_core and bloc', () {
    expect(
      checkFile(
        'packages/steady_features/lib/a.dart',
        "import 'package:steady_core/steady_core.dart';\n"
            "import 'package:bloc/bloc.dart';",
        'steady_features',
      ),
      isEmpty,
    );
  });

  test('feature UI may not reach data or sources', () {
    final v = checkFile(
      'app/lib/features/today/today_screen.dart',
      "import 'package:steady_ui/steady_ui.dart';\n"
          "import 'package:steady_data/steady_data.dart';\n"
          "export 'package:source_health/source_health.dart';",
      'steady',
    );
    expect(v.map((e) => e.line), [2, 3]);
  });

  test('composition root may wire everything', () {
    expect(
      checkFile(
        'app/lib/app/dependencies.dart',
        "import 'package:source_health/source_health.dart';",
        'steady',
      ),
      isEmpty,
    );
  });

  test('a source may import itself but not another source', () {
    const path = 'packages/sources/source_librelinkup/lib/a.dart';
    expect(
      checkFile(
        path,
        "import 'package:source_librelinkup/src/b.dart';",
        'source_librelinkup',
      ),
      isEmpty,
    );
    expect(
      checkFile(
        path,
        "import 'package:source_demo/source_demo.dart';",
        'source_librelinkup',
      ),
      hasLength(1),
    );
  });

  test('double quotes and relative imports are handled', () {
    expect(
      checkFile(
        'packages/steady_core/lib/a.dart',
        'import "dart:ui";\nimport \'b.dart\';',
        'steady_core',
      ),
      hasLength(1),
    );
  });
}
