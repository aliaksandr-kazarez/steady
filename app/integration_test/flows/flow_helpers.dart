import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:steady/app/app.dart';
import 'package:steady/app/dependencies.dart';

/// Pumps the whole app and waits for the first screen.
Future<void> startApp(WidgetTester tester, AppDependencies deps) async {
  await tester.pumpWidget(SteadyApp(dependencies: deps));
  await tester.pumpAndSettle();
}

/// Scrolls the front page's list (or the list keyed [within]) until
/// [finder] is built. Lists build lazily, so on a phone screen a row far
/// down (or one scrolled past) may not exist yet. Tries forward first,
/// then back. Does nothing when [finder] already finds something or no
/// such list is showing.
Future<void> reveal(
  WidgetTester tester,
  Finder finder, {
  String within = 'page.scroll',
}) async {
  if (finder.evaluate().isNotEmpty) return;
  final page = find.byKey(Key(within));
  if (page.evaluate().isEmpty) return;
  final list = find
      .descendant(of: page.last, matching: find.byType(Scrollable))
      .first;
  try {
    await tester.scrollUntilVisible(finder, 200, scrollable: list);
  } on StateError {
    await tester.scrollUntilVisible(finder, -200, scrollable: list);
  }
  await tester.pumpAndSettle();
}

/// Taps the widget with [key] and settles.
Future<void> tapKey(WidgetTester tester, String key) async {
  final f = find.byKey(Key(key));
  await reveal(tester, f);
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

/// Unmounts the app so sources and sync stop before the test ends.
Future<void> endApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pumpAndSettle();
}
