import 'package:steady_core/steady_core.dart';
import 'package:steady_core/testing.dart';
import 'package:steady_features/steady_features.dart';
import 'package:test/test.dart';

import 'fixtures.dart';

final class RecordingSharer implements ReportSharer {
  final shared = <(List<int>, String, String)>[];
  Object? failWith;

  @override
  Future<void> share(
    List<int> bytes, {
    required String fileName,
    required String subject,
  }) async {
    if (failWith != null) throw failWith!;
    shared.add((bytes, fileName, subject));
  }
}

void main() {
  InsightsInputs inputs({AppSettings settings = const AppSettings()}) =>
      InsightsInputs(
        readings: InMemoryGlucoseRepository(
          readings: readings(now.subtract(const Duration(days: 30)), now),
        ),
        logs: InMemoryLogRepository(),
        activity: InMemoryActivityRepository(),
        settings: InMemorySettingsStore(settings),
        clock: () => now,
      );

  test('mondayOf', () {
    expect(mondayOf(now), DateTime(2026, 11, 30));
    expect(mondayOf(DateTime(2026, 11, 29, 23)), DateTime(2026, 11, 23));
    expect(mondayOf(DateTime(2026, 11, 25)), DateTime(2026, 11, 23));
  });

  group('WeeklyReport', () {
    Future<WeeklyReport> report(
      DateTime weekStart, {
      AppSettings settings = const AppSettings(),
      bool use24h = true,
    }) async {
      final data = await inputs(settings: settings)
          .load(TimeRange(now.subtract(const Duration(days: 30)), now));
      return WeeklyReport.compute(
        data: data,
        weekStart: weekStart,
        now: now,
        use24h: use24h,
      );
    }

    test('last complete week', () async {
      final r = await report(DateTime(2026, 11, 23));
      expect(r.heading, 'Last week');
      expect(r.dateLine, '23 to 29 Nov 2026');
      expect(r.soFar, isNull);
      expect(r.unitNote, 'Glucose in mg/dL.');
      expect(r.created, 'Created on 30 Nov 2026.');
      expect(r.fileName, 'steady-week-2026-11-23.pdf');
      expect(r.rows.first.label, 'Time in range (70 to 180 mg/dL)');
      expect(r.rows.first.value, '100%');
      expect(r.methodology, isNotEmpty);
      expect(r.footer, Templates.footer);
    });

    test('this week so far', () async {
      final r = await report(DateTime(2026, 11, 30), use24h: false);
      expect(r.heading, 'This week');
      expect(r.dateLine, '30 Nov to 6 Dec 2026');
      expect(r.soFar, 'So far, up to 9:41 AM today.');
    });

    test('an older week across a month end, in mmol/L', () async {
      final r = await report(
        DateTime(2026, 11, 2),
        settings: const AppSettings(unit: GlucoseUnit.mmol),
      );
      expect(r.heading, 'Week of 2 Nov');
      expect(r.unitNote, 'Glucose in mmol/L.');
      expect(r.rows.first.label, 'Time in range (3.9 to 10.0 mmol/L)');
      final across = await report(DateTime(2026, 10, 26));
      expect(across.dateLine, '26 Oct to 1 Nov 2026');
    });

    test('no forbidden wording anywhere in the report', () async {
      final r = await report(DateTime(2026, 11, 23));
      for (final s in [
        r.title,
        r.heading,
        r.dateLine,
        r.unitNote,
        r.numbersTitle,
        r.patternsTitle,
        r.methodologyTitle,
        r.footer,
        r.created,
        for (final row in r.rows) ...[row.label, row.value, ?row.note],
        for (final p in [...r.patterns, ...r.methodology]) ...[p.title, p.body],
      ]) {
        expect(findForbiddenWording(s), isEmpty, reason: s);
      }
    });
  });

  group('WeeklySummaryCubit', () {
    late RecordingSharer sharer;
    late List<ClinicReport> rendered;
    late WeeklySummaryCubit cubit;

    setUp(() {
      sharer = RecordingSharer();
      rendered = [];
      cubit = WeeklySummaryCubit(
        inputs: inputs(),
        render: (r, {name}) async {
          rendered.add(r);
          return [1, 2, 3];
        },
        sharer: sharer,
        sourceName: (_) => 'Sample data',
      );
    });

    tearDown(() => cubit.close());

    test('starts on the last complete week', () async {
      expect(cubit.state.weekStart, DateTime(2026, 11, 23));
      expect(cubit.state.loading, isTrue);
      expect(cubit.state.canNext, isTrue);
      await cubit.start();
      expect(cubit.state.loading, isFalse);
      expect(cubit.state.report!.heading, 'Last week');
    });

    test('pages to this week and back', () async {
      await cubit.start();
      await cubit.next();
      expect(cubit.state.report!.heading, 'This week');
      expect(cubit.state.canNext, isFalse);
      await cubit.next(); // no week after this one
      expect(cubit.state.weekStart, DateTime(2026, 11, 30));
      await cubit.previous();
      await cubit.previous();
      expect(cubit.state.report!.heading, 'Week of 16 Nov');
      expect(cubit.canPrevious, isTrue);
    });

    test(
      'share renders the week as a report and hands it to the sheet',
      () async {
        await cubit.start();
        await cubit.share();
        final r = rendered.single;
        expect(r.dayCount, 7);
        expect(r.periodLine, '7 days: 23 to 29 Nov 2026');
        expect(r.detailLine, startsWith('Sample data'));
        final (bytes, name, subject) = sharer.shared.single;
        expect(bytes, [1, 2, 3]);
        expect(name, 'steady-report-2026-11-23-7d.pdf');
        expect(subject, 'Steady glucose report, 23 to 29 Nov 2026');
        expect(cubit.state.sharing, isFalse);
        expect(cubit.state.shareError, isNull);
      },
    );

    test('a failed share says so and can be retried', () async {
      await cubit.start();
      sharer.failWith = StateError('no sheet');
      await cubit.share();
      expect(cubit.state.shareError, Templates.weeklyShareFailed);
      sharer.failWith = null;
      await cubit.share();
      expect(cubit.state.shareError, isNull);
      expect(sharer.shared, hasLength(1));
    });

    test('share does nothing while loading', () async {
      await cubit.share();
      expect(rendered, isEmpty);
    });
  });
}
