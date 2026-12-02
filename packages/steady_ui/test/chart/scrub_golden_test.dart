@Tags(['golden'])
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:steady_ui/gallery.dart';
import 'package:steady_ui/steady_ui.dart';

import '../helpers.dart';

/// The scrub readout is the one chart state the catalog cannot show, since
/// it only exists while a finger is down.
void main() {
  final entries = {
    for (final e in steadyCatalog)
      if (e.name.startsWith('glucose_chart')) e.name: e,
  };

  Future<void> scrub(
    WidgetTester tester,
    String entry,
    double dx,
    String golden, {
    SteadyThemeData? theme,
  }) async {
    final e = entries[entry]!;
    await pumpThemed(
      tester,
      Builder(builder: e.builder),
      theme: theme,
      height: e.height,
    );
    final gesture = await tester.startGesture(
      tester.getTopLeft(find.byType(GlucoseChart)) + Offset(dx, 110),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await expectLater(
      find.byType(CatalogFrame),
      matchesGoldenFile('goldens/$golden.png'),
    );
    await gesture.up();
  }

  testWidgets('scrub on the peak, dark', (tester) async {
    await scrub(tester, 'glucose_chart_3h', 187, 'scrub_peak_dark');
  });

  testWidgets('scrub in range, light', (tester) async {
    await scrub(
      tester,
      'glucose_chart_12h',
      200,
      'scrub_in_range_light',
      theme: SteadyThemeData.light(),
    );
  });

  testWidgets('scrub on a low at the left edge, dark', (tester) async {
    await scrub(tester, 'glucose_chart_low', 104, 'scrub_low_dark');
  });

  testWidgets('scrub in a gap, dark', (tester) async {
    await scrub(tester, 'glucose_chart_gap', 145, 'scrub_gap_dark');
  });
}
