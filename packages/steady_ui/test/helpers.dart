import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:steady_ui/gallery.dart';
import 'package:steady_ui/steady_ui.dart';

/// Pumps [child] themed, inside a CupertinoApp, at 390 wide.
Future<void> pumpThemed(
  WidgetTester tester,
  Widget child, {
  SteadyThemeData? theme,
  double textScale = 1,
  double height = 300,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(390, height);
  addTearDown(tester.view.reset);
  final data = theme ?? SteadyThemeData.dark();
  await tester.pumpWidget(
    CupertinoApp(
      debugShowCheckedModeBanner: false,
      theme: data.cupertino,
      builder: (context, _) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: CatalogFrame(
          theme: data,
          child: Align(alignment: Alignment.topLeft, child: child),
        ),
      ),
    ),
  );
}
