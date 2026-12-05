@Tags(['golden'])
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:steady_ui/gallery.dart';
import 'package:steady_ui/steady_ui.dart';

import '../helpers.dart';

/// Every catalog entry in dark, light and large text (1.6x).
void main() {
  final variants = <String, (SteadyThemeData, double)>{
    'dark': (SteadyThemeData.dark(), 1.0),
    'light': (SteadyThemeData.light(), 1.0),
    'dark_large': (SteadyThemeData.dark(), 1.6),
  };

  for (final entry in steadyCatalog) {
    for (final v in variants.entries) {
      testWidgets('${entry.name} ${v.key}', (tester) async {
        final (theme, scale) = v.value;
        final height = scale > 1
            ? entry.largeHeight ?? entry.height * 1.7
            : entry.height;
        await pumpThemed(
          tester,
          Builder(builder: entry.builder),
          theme: theme,
          textScale: scale,
          height: height,
        );
        await expectLater(
          find.byType(CatalogFrame),
          matchesGoldenFile('${entry.name}/${v.key}.png'),
        );
      });
    }
  }
}
