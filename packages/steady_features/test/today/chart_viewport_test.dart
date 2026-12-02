import 'package:steady_core/steady_core.dart';
import 'package:steady_features/steady_features.dart';
import 'package:test/test.dart';

void main() {
  final now = DateTime.utc(2026, 11, 30, 12);
  final earliest = DateTime.utc(2026, 11, 1);
  const h12 = Duration(hours: 12);
  const live = ChartViewport(span: h12);

  ChartViewport pan(ChartViewport v, Duration d) =>
      v.pannedBy(d, now: now, earliest: earliest);

  group('ChartViewport', () {
    test('a live chart ends now and is about now', () {
      expect(live.isLive, isTrue);
      expect(live.window(now), TimeRange(now.subtract(h12), now));
      expect(live.focus(now), now);
      final later = now.add(const Duration(minutes: 5));
      expect(live.window(later).end, later);
    });

    test('panning back pins the edge; the focus is the middle', () {
      final v = pan(live, const Duration(hours: 30));
      expect(v.isLive, isFalse);
      expect(v.end, now.subtract(const Duration(hours: 30)));
      expect(v.focus(now), now.subtract(const Duration(hours: 36)));
      // A pinned chart does not move with the clock.
      expect(v.window(now.add(const Duration(hours: 1))).end, v.end);
    });

    test('never passes now, and goes live when it gets there', () {
      final back = pan(live, const Duration(hours: 4));
      expect(pan(back, const Duration(hours: -4)).isLive, isTrue);
      expect(pan(back, const Duration(hours: -9)).isLive, isTrue);
      expect(pan(live, const Duration(hours: -1)), live);
    });

    test('snaps to live just short of now', () {
      // Half a percent of 12 hours is 3.6 minutes.
      expect(pan(live, const Duration(minutes: 3)).isLive, isTrue);
      expect(pan(live, const Duration(minutes: 4)).isLive, isFalse);
    });

    test('stops with the oldest reading a quarter of the way in', () {
      final v = pan(live, const Duration(days: 365));
      expect(v.end, earliest.add(const Duration(hours: 9)));
      expect(v.window(now).start, earliest.subtract(const Duration(hours: 3)));
      expect(v.canGoBack(now, earliest), isFalse);
      expect(pan(v, const Duration(hours: 1)), v);
      expect(
        pan(v, const Duration(hours: -1)).canGoBack(now, earliest),
        isTrue,
      );
    });

    test('with no readings, or only recent ones, it stays live', () {
      expect(live.pannedBy(h12, now: now, earliest: null).isLive, isTrue);
      expect(live.canGoBack(now, null), isFalse);
      final recent = now.subtract(const Duration(hours: 2));
      expect(live.pannedBy(h12, now: now, earliest: recent).isLive, isTrue);
      expect(live.canGoBack(now, recent), isFalse);
      // More than three quarters of a window of data is enough to move.
      expect(
        live.canGoBack(now, now.subtract(const Duration(hours: 10))),
        isTrue,
      );
    });

    test('showing a day: all of it, at least 24 hours wide', () {
      final day = TimeRange(
        DateTime.utc(2026, 11, 27),
        DateTime.utc(2026, 11, 28),
      );
      final v = live.showingDay(day, now: now, earliest: earliest);
      expect(v.span, const Duration(hours: 24));
      expect(v.window(now), day);
      expect(v.focus(now), DateTime.utc(2026, 11, 27, 12));
      // A week-long chart keeps its span and ends with the day.
      const week = ChartViewport(span: Duration(days: 7));
      final w = week.showingDay(day, now: now, earliest: earliest);
      expect(w.span, const Duration(days: 7));
      expect(w.end, day.end);
    });

    test('showing today, or later, is live', () {
      final today = TimeRange(
        DateTime.utc(2026, 11, 30),
        DateTime.utc(2026, 12, 1),
      );
      final v = pan(
        live,
        const Duration(days: 3),
      ).showingDay(today, now: now, earliest: earliest);
      expect(v.isLive, isTrue);
      expect(v.span, const Duration(hours: 24));
    });

    test('showing a day before the first reading stops at the oldest', () {
      final day = TimeRange(
        DateTime.utc(2026, 10, 1),
        DateTime.utc(2026, 10, 2),
      );
      final v = live.showingDay(day, now: now, earliest: earliest);
      expect(v.end, earliest.add(const Duration(hours: 18)));
    });

    test('a new zoom keeps a live chart live', () {
      final v = live.withSpan(
        const Duration(hours: 3),
        now: now,
        earliest: earliest,
      );
      expect(v.isLive, isTrue);
      expect(v.span, const Duration(hours: 3));
    });

    test('a new zoom keeps the middle of a moved chart', () {
      final v = pan(live, const Duration(days: 5));
      final middle = v.focus(now);
      for (final span in const [Duration(hours: 3), Duration(hours: 24)]) {
        final z = v.withSpan(span, now: now, earliest: earliest);
        expect(z.span, span);
        expect(z.focus(now), middle);
      }
    });

    test('zooming out near now goes live instead of past it', () {
      final v = pan(live, const Duration(hours: 8));
      final z = v.withSpan(
        const Duration(days: 7),
        now: now,
        earliest: earliest,
      );
      expect(z.isLive, isTrue);
    });

    test('toLive and equality', () {
      final v = pan(live, const Duration(hours: 30));
      expect(v.toLive(), live);
      expect(v, pan(live, const Duration(hours: 30)));
      expect(v.hashCode, pan(live, const Duration(hours: 30)).hashCode);
      expect(v == live, isFalse);
      expect(live.toString(), contains('live'));
    });

    test('the edge is kept in UTC whatever it was given in', () {
      final local = DateTime(2026, 11, 30, 12);
      final v = live.pannedBy(
        const Duration(days: 2),
        now: local,
        earliest: earliest,
      );
      expect(v.end!.isUtc, isTrue);
      expect(v.end, local.subtract(const Duration(days: 2)).toUtc());
    });
  });

  group('TodayWindow', () {
    test('labels', () {
      expect(TodayWindow.values.map((w) => w.label), [
        '3H',
        '6H',
        '12H',
        '24H',
        '7D',
      ]);
    });
  });

  group('TodayCopy for days', () {
    final today = DateTime(2026, 11, 30);
    test('day labels', () {
      expect(TodayCopy.dayLabel(today, today), 'Today');
      expect(TodayCopy.dayLabel(DateTime(2026, 11, 29), today), 'Yesterday');
      expect(TodayCopy.dayLabel(DateTime(2026, 11, 28), today), 'Sat 28 Nov');
      expect(
        TodayCopy.dayLabel(DateTime(2025, 12, 31), today),
        'Wed 31 Dec 2025',
      );
    });

    test('the date line and chart ticks are local', () {
      expect(
        TodayCopy.dateLine(DateTime(2026, 11, 30, 9, 41)),
        'Monday 30 November',
      );
      expect(TodayCopy.tick(DateTime(2026, 11, 28)), '28 Nov');
      expect(TodayCopy.tick(DateTime(2026, 11, 28, 9)), '09:00');
    });

    test('chart summary', () {
      expect(
        TodayCopy.chartSummary(
          hours: 168,
          now: '110',
          trend: 'Steady',
          peak: '150',
          peakAt: DateTime(2026, 11, 30, 8, 5),
        ),
        'Glucose, last 7 days. Now 110, steady. Peak 150 at 08:05.',
      );
      expect(
        TodayCopy.chartSummary(
          until: 'Yesterday 14:00',
          hours: 12,
          now: '110',
          trend: 'Steady',
          peak: null,
          peakAt: null,
        ),
        'Glucose, 12 hours to Yesterday 14:00. No readings.',
      );
    });
  });
}
