import 'package:steady_core/steady_core.dart';
import 'package:steady_core/testing.dart';
import 'package:steady_features/steady_features.dart';
import 'package:test/test.dart';

/// Local 09:41 on 30 November 2026, as the app's clock returns it.
final _now = DateTime(2026, 11, 30, 9, 41);

Duration _local(DateTime t) => t.toLocal().timeZoneOffset;

/// A meal at local wall-clock [h]:[m] on [day] of November 2026.
MealEntry _meal(
  String id,
  String title, {
  int day = 30,
  int h = 8,
  int m = 0,
  List<String> tags = const [],
  String? note,
}) {
  final t = DateTime(2026, 11, day, h, m);
  return MealEntry(
    id: id,
    time: t,
    utcOffset: _local(t),
    title: title,
    tags: tags,
    note: note,
  );
}

void main() {
  group('LogCopy', () {
    test('time chip', () {
      final today = DateTime.utc(2026, 11, 30, 9, 41);
      expect(LogCopy.timeChip(today, today, now: true), 'Now, 09:41');
      expect(
        LogCopy.timeChip(DateTime.utc(2026, 11, 30, 8, 5), today),
        '08:05',
      );
      expect(
        LogCopy.timeChip(DateTime.utc(2026, 11, 29, 21, 30), today),
        'Yesterday, 21:30',
      );
      expect(
        LogCopy.timeChip(DateTime.utc(2026, 11, 27, 12, 5), today),
        '27 Nov, 12:05',
      );
    });

    test('day names and date lines', () {
      final today = DateTime(2026, 11, 30);
      expect(LogCopy.dayName(today, today), 'Today');
      expect(LogCopy.dayName(DateTime(2026, 11, 29), today), 'Yesterday');
      expect(LogCopy.dayName(DateTime(2026, 11, 28), today), 'Saturday');
      expect(LogCopy.dateLine(today, today), '30 November');
      expect(
        LogCopy.dateLine(DateTime(2025, 12, 31), today),
        '31 December 2025',
      );
    });

    test('minutes', () {
      expect(LogCopy.minutes(30), '30 min');
      expect(LogCopy.minutes(60), '1 h');
      expect(LogCopy.minutes(75), '1 h 15 min');
    });

    test('meal slots', () {
      expect(mealSlotAt(7), MealSlot.breakfast);
      expect(mealSlotAt(12), MealSlot.lunch);
      expect(mealSlotAt(19), MealSlot.dinner);
      expect(mealSlotAt(16), MealSlot.snack);
      expect(mealSlotAt(23), MealSlot.snack);
    });

    test('portion tags round-trip and keep other tags', () {
      expect(PortionTag.read(const []), Portion.regular);
      final tags = PortionTag.write(const [
        'home',
        'portion:small',
      ], Portion.large);
      expect(tags, ['home', 'portion:large']);
      expect(PortionTag.read(tags), Portion.large);
    });

    test('copy has no advice words', () {
      final all = [
        LogCopy.emptyToday,
        LogCopy.emptyPastDay,
        LogCopy.emptyDayTitle,
        for (final s in MealSlot.values) LogCopy.usually(s),
        for (final k in ActivityKind.values) LogCopy.activity(k),
      ].join(' ').toLowerCase();
      for (final w in ['should', 'avoid', 'dose', 'bad', 'good', 'healthy']) {
        expect(all, isNot(contains(w)), reason: w);
      }
    });
  });

  group('recentMeals', () {
    test('distinct titles, newest first, with usual slot', () {
      final meals = recentMeals([
        _meal('1', 'Oatmeal', day: 27, h: 7),
        _meal('2', 'Pasta', day: 28, h: 19),
        _meal('3', 'oatmeal ', day: 29, h: 8),
        _meal('4', 'Oatmeal', day: 26, h: 20),
        _meal('5', 'Chicken salad', day: 30, h: 12),
      ]);
      expect(meals, const [
        RecentMeal(title: 'Chicken salad', subtitle: 'Usually lunch'),
        RecentMeal(title: 'oatmeal', subtitle: 'Usually breakfast'),
        RecentMeal(title: 'Pasta', subtitle: 'Usually dinner'),
      ]);
    });

    test('limits and skips blank titles', () {
      final meals = recentMeals([
        for (var i = 0; i < 6; i++) _meal('$i', 'Meal $i', h: 8 + i),
        _meal('x', '  '),
      ], limit: 4);
      expect(meals.map((m) => m.title), [
        'Meal 5',
        'Meal 4',
        'Meal 3',
        'Meal 2',
      ]);
    });
  });

  group('LogEditorCubit', () {
    late InMemoryLogRepository logs;
    late FakeClock clock;

    LogEditorCubit cubit() => LogEditorCubit(
      logs: logs,
      clock: clock.call,
      ids: sequentialIds(),
      offsetOf: _local,
    );

    setUp(() {
      logs = InMemoryLogRepository();
      clock = FakeClock(_now);
    });

    test('new meal starts at now with recent meals', () async {
      await logs.save(_meal('old', 'Oatmeal', day: 29, h: 7));
      final c = cubit();
      expect(c.state.status, LogEditorStatus.loading);
      await c.startNew();
      expect(c.state.status, LogEditorStatus.editing);
      expect(c.state.kind, LogKind.meal);
      expect(c.state.timeLabel, 'Now, 09:41');
      expect(c.state.recent.single.title, 'Oatmeal');
      expect(c.state.canSave, isFalse);
      await c.close();
    });

    test('a new entry can start at a past time, even an old one', () async {
      final c = cubit();
      // A rise picked on the chart ten days back, seconds dropped.
      final rise = _now.subtract(const Duration(days: 10, seconds: -20));
      await c.startNew(time: rise);
      expect(c.state.isNew, isTrue);
      expect(c.state.time, _now.subtract(const Duration(days: 10)).toUtc());
      expect(c.state.timeLabel, isNot(startsWith('Now')));
      // The picker reaches that far back.
      expect(c.state.earliest!.isAfter(c.state.time!), isFalse);
      c.setTitle('Lunch');
      await c.save();
      final saved = await logs.byId('id-1') as MealEntry;
      expect(saved.time, _now.subtract(const Duration(days: 10)).toUtc());
      await c.close();

      // A time that is not in the past means now.
      final d = cubit();
      await d.startNew(time: _now.add(const Duration(hours: 1)));
      expect(d.state.time, isNull);
      expect(d.state.timeLabel, 'Now, 09:41');
      await d.close();
    });

    test('saves a meal at the moment of saving, with portion', () async {
      final c = cubit();
      await c.startNew();
      c.setTitle('  Greek yogurt, berries ');
      c.setPortion(Portion.small);
      expect(c.state.canSave, isTrue);
      clock.advance(const Duration(minutes: 2));
      await c.save();
      expect(c.state.status, LogEditorStatus.saved);
      final saved = await logs.byId('id-1') as MealEntry;
      expect(saved.title, 'Greek yogurt, berries');
      expect(saved.time, _now.add(const Duration(minutes: 2)).toUtc());
      expect(saved.utcOffset, _local(_now));
      expect(saved.tags, ['portion:small']);
      await c.close();
    });

    test('recent meal fills the title', () async {
      await logs.save(_meal('old', 'Pasta', day: 29, h: 19));
      final c = cubit();
      await c.startNew();
      c.pickRecent(c.state.recent.first);
      expect(c.state.title, 'Pasta');
      await c.close();
    });

    test('activity: duration steps and bounds', () async {
      final c = cubit();
      await c.startNew(kind: LogKind.activity);
      expect(c.state.minutes, 30);
      c.moreMinutes();
      expect(c.state.minutes, 35);
      for (var i = 0; i < 10; i++) {
        c.lessMinutes();
      }
      expect(c.state.minutes, 5);
      for (var i = 0; i < 200; i++) {
        c.moreMinutes();
      }
      expect(c.state.minutes, LogEditorCubit.maxMinutes);
      await c.close();
    });

    test('saves an activity that started earlier', () async {
      final c = cubit();
      await c.startNew();
      c.setKind(LogKind.activity);
      c.setActivity(ActivityKind.cycle);
      c.lessMinutes();
      c.setTime(DateTime(2026, 11, 30, 8, 40, 33));
      expect(c.state.timeLabel, '08:40');
      await c.save();
      final saved = await logs.byId('id-1') as ActivityEntry;
      expect(saved.kind, ActivityKind.cycle);
      expect(saved.duration, const Duration(minutes: 25));
      expect(saved.time, DateTime(2026, 11, 30, 8, 40).toUtc());
      expect(saved.origin, EntryOrigin.manual);
      await c.close();
    });

    test('time is clamped to now and the picker window', () async {
      final c = cubit();
      await c.startNew();
      c.setTime(_now.add(const Duration(hours: 2)));
      expect(c.state.time, _now.toUtc());
      c.setTime(_now.subtract(const Duration(days: 30)));
      expect(c.state.time, _now.subtract(LogEditorCubit.pickerWindow).toUtc());
      c.setTime(DateTime(2026, 11, 29, 21, 30));
      expect(c.state.timeLabel, 'Yesterday, 21:30');
      expect(c.state.latest, _now);
      await c.close();
    });

    test('note tags toggle words in the text', () async {
      final c = cubit();
      await c.startNew(kind: LogKind.note);
      c.toggleTag('Stress');
      expect(c.state.note, 'Stress');
      expect(c.state.canSave, isTrue);
      c.setNote('Slept badly');
      c.toggleTag('Sleep');
      expect(c.state.note, 'Slept badly, Sleep');
      expect(c.state.hasTag('Sleep'), isTrue);
      c.toggleTag('Alcohol');
      c.toggleTag('Sleep');
      expect(c.state.note, 'Slept badly, Alcohol');
      c.setNote('stress at work');
      expect(c.state.hasTag('Stress'), isTrue);
      c.toggleTag('Stress');
      expect(c.state.note, 'at work');
      await c.save();
      expect((await logs.byId('id-1') as NoteEntry).text, 'at work');
      await c.close();
    });

    test('empty input cannot be saved', () async {
      final c = cubit();
      await c.startNew();
      c.setTitle('   ');
      await c.save();
      expect(c.state.status, LogEditorStatus.editing);
      c.setKind(LogKind.note);
      expect(c.state.canSave, isFalse);
      expect(await logs.range(DateTime.utc(2000), DateTime.utc(3000)), isEmpty);
      await c.close();
    });

    test('edits a meal, keeping id, offset, photo and other tags', () async {
      final t = DateTime.utc(2026, 11, 29, 23);
      await logs.save(
        MealEntry(
          id: 'm1',
          time: t,
          utcOffset: const Duration(hours: 9),
          title: 'Ramen',
          photoPath: 'photos/m1.jpg',
          tags: const ['travel', 'portion:large'],
          note: 'Tokyo',
        ),
      );
      final c = cubit();
      await c.startEdit('m1');
      expect(c.state.isNew, isFalse);
      expect(c.state.title, 'Ramen');
      expect(c.state.portion, Portion.large);
      expect(c.state.recent, isEmpty);
      c.setKind(LogKind.note);
      expect(c.state.kind, LogKind.meal, reason: 'kind is fixed when editing');
      c.setTitle('Ramen with egg');
      c.setPortion(Portion.regular);
      await c.save();
      final saved = await logs.byId('m1') as MealEntry;
      expect(saved.title, 'Ramen with egg');
      expect(saved.time, t);
      expect(saved.utcOffset, const Duration(hours: 9));
      expect(saved.photoPath, 'photos/m1.jpg');
      expect(saved.note, 'Tokyo');
      expect(saved.tags, ['travel', 'portion:regular']);
      await c.close();
    });

    test(
      'moving the time of an edited entry takes the current offset',
      () async {
        await logs.save(
          ActivityEntry(
            id: 'a1',
            time: DateTime.utc(2026, 11, 29, 23),
            utcOffset: const Duration(hours: 9),
            kind: ActivityKind.walk,
            duration: const Duration(minutes: 40),
            origin: EntryOrigin.health,
          ),
        );
        final c = cubit();
        await c.startEdit('a1');
        expect(c.state.minutes, 40);
        final moved = DateTime(2026, 11, 30, 7);
        c.setTime(moved);
        await c.save();
        final saved = await logs.byId('a1') as ActivityEntry;
        expect(saved.time, moved.toUtc());
        expect(saved.utcOffset, _local(moved));
        expect(saved.origin, EntryOrigin.health);
        await c.close();
      },
    );

    test('deletes the edited entry', () async {
      await logs.save(_meal('m1', 'Toast'));
      final c = cubit();
      await c.startEdit('m1');
      await c.delete();
      expect(c.state.status, LogEditorStatus.deleted);
      expect(await logs.byId('m1'), isNull);
      await c.close();
    });

    test('editing a missing entry reports not found', () async {
      final c = cubit();
      await c.startEdit('nope');
      expect(c.state.status, LogEditorStatus.notFound);
      await c.close();
    });
  });
}
