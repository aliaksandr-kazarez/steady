import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:steady_core/steady_core.dart';
import 'package:steady_features/steady_features.dart' show SteadyGuide;
import 'package:steady_ui/steady_ui.dart' show ReadRow;

import 'e2e_dependencies.dart';
import 'flow_helpers.dart';

const _onboarded = AppSettings(
  activeSource: SourceId.demo,
  disclaimerAccepted: true,
  onboardingComplete: true,
);

/// With the real bundled content: Home offers a read that fits the day,
/// opening it marks it as read, and Settings > Library lists every read
/// with how many have been opened.
Future<void> readInContextAndLibrary(WidgetTester tester) async {
  final deps = e2eDependencies(settings: _onboarded);
  await startApp(tester, deps);

  // Home: one read, with why it is offered.
  final offer = find.byKey(const Key('read.home'));
  await reveal(tester, offer);
  expect(offer, findsOneWidget);
  // The app has loaded the content by now, so this answers at once.
  final all = await deps.content.all();
  // Steady's own pages are listed and counted with the reads.
  final total = all.length + SteadyGuide.values.length;
  var row = tester.widget<ReadRow>(offer);
  expect(row.read, isFalse);
  expect(row.reason, isNotEmpty);
  final first = all.firstWhere((s) => s.title == row.title);

  await tapKey(tester, 'read.home');
  expect(find.text(first.title), findsWidgets);
  for (final f in [
    find.byKey(const Key('snack.takeaway')),
    find.byKey(const Key('snack.source')),
    find.text(first.sources.first.label),
    find.text(first.sources.first.url),
    find.textContaining('Not medical advice'),
  ]) {
    await reveal(tester, f);
    expect(f, findsWidgets);
  }
  expect(await deps.reads.read(), contains(first.id));

  // The read ends with the way to all of them, and how many are opened.
  final allReads = find.byKey(const Key('snack.library'));
  await reveal(tester, allReads);
  expect(
    find.descendant(of: allReads, matching: find.text('1 of $total read')),
    findsOneWidget,
  );

  // Back on Home the same read stays, now marked as read.
  await tapKey(tester, 'page.back');
  await reveal(tester, offer);
  row = tester.widget<ReadRow>(offer);
  expect(row.title, first.title);
  expect(row.read, isTrue);

  // Settings > Library: the count, the check, and every other read.
  await tapKey(tester, 'tab.settings');
  final library = find.byKey(const Key('settings.library'));
  await reveal(tester, library);
  expect(
    find.descendant(of: library, matching: find.text('1 of $total read')),
    findsOneWidget,
  );
  await tapKey(tester, 'settings.library');
  expect(find.text('1 of $total read'), findsOneWidget);
  final check = find.byKey(Key('library.read.${first.id}'));
  await reveal(tester, check);
  expect(check, findsOneWidget);

  final second = all.firstWhere((s) => s.id != first.id);
  await tapKey(tester, 'library.snack.${second.id}');
  expect(find.text(second.title), findsWidgets);
  await tapKey(tester, 'page.back');
  final progress = find.byKey(const Key('library.progress'));
  await reveal(tester, progress);
  expect(tester.widget<Text>(progress).data, '2 of $total read');
  await reveal(tester, find.byKey(Key('library.read.${second.id}')));

  // From a read, "All reads" leads back to the Library.
  final third = all.firstWhere((s) => s.id != first.id && s.id != second.id);
  await tapKey(tester, 'library.snack.${third.id}');
  await reveal(tester, allReads);
  await tapKey(tester, 'snack.library');
  expect(find.byKey(const Key('snack.library')), findsNothing);
  await reveal(tester, progress);
  expect(tester.widget<Text>(progress).data, '3 of $total read');
  expect(find.byKey(Key('library.read.${second.id}')), findsOneWidget);

  // Insights offers a read too.
  await tapKey(tester, 'tab.insights');
  final insights = find.byKey(const Key('read.insights'));
  await reveal(tester, insights);
  expect(insights, findsOneWidget);
  await endApp(tester);
}

/// Settings > Library > About Steady: what Steady is and how the numbers
/// are worked out are listed first and get a check once opened; About
/// leads on to the methodology and the open-source page.
Future<void> aboutSteadyInLibrary(WidgetTester tester) async {
  final deps = e2eDependencies(
    settings: const AppSettings(
      activeSource: SourceId.demo,
      disclaimerAccepted: true,
      onboardingComplete: true,
    ),
  );
  await startApp(tester, deps);
  await tapKey(tester, 'tab.settings');
  await tapKey(tester, 'settings.library');
  expect(find.byKey(const Key('library.steady')), findsOneWidget);
  expect(
    find.text('0 of ${(await deps.content.all()).length + 2} read'),
    findsOneWidget,
  );

  await tapKey(tester, 'library.guide.about');
  // Written like a read: paragraphs, a takeaway and what it is based on.
  expect(find.textContaining('not a medical device'), findsWidgets);
  await reveal(tester, find.byKey(const Key('snack.takeaway')));
  expect(find.byKey(const Key('snack.takeaway')), findsOneWidget);
  await tapKey(tester, 'about.methodology');
  await reveal(tester, find.textContaining('GMI (%) = 3.31'));
  expect(find.textContaining('GMI (%) = 3.31'), findsOneWidget);
  await tapKey(tester, 'page.back');
  await tapKey(tester, 'page.back');

  // Both pages now count as read.
  await reveal(tester, find.byKey(const Key('library.read.steady.about')));
  expect(find.byKey(const Key('library.read.steady.about')), findsOneWidget);
  expect(
    find.byKey(const Key('library.read.steady.methodology')),
    findsOneWidget,
  );
  await endApp(tester);
}
