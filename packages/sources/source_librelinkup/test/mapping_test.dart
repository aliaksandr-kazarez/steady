import 'package:source_librelinkup/source_librelinkup.dart';
import 'package:source_librelinkup/testing.dart';
import 'package:steady_core/steady_core.dart';
import 'package:test/test.dart';

void main() {
  group('parseFactoryTimestamp', () {
    test('reads the US 12-hour format as UTC', () {
      expect(
        parseFactoryTimestamp('11/30/2026 5:41:00 PM'),
        DateTime.utc(2026, 11, 30, 17, 41),
      );
      expect(
        parseFactoryTimestamp('1/2/2026 9:05:07 AM'),
        DateTime.utc(2026, 1, 2, 9, 5, 7),
      );
    });

    test('12 AM is midnight and 12 PM is noon', () {
      expect(
        parseFactoryTimestamp('11/30/2026 12:10:00 AM'),
        DateTime.utc(2026, 11, 30, 0, 10),
      );
      expect(
        parseFactoryTimestamp('11/30/2026 12:10:00 PM'),
        DateTime.utc(2026, 11, 30, 12, 10),
      );
    });

    test('rejects other formats and impossible dates', () {
      for (final bad in [
        '2026-11-30T17:41:00Z',
        '11/30/2026 17:41:00',
        '13/01/2026 1:00:00 PM',
        '2/31/2026 1:00:00 PM',
        '11/30/2026 0:10:00 AM',
        '',
      ]) {
        expect(parseFactoryTimestamp(bad), isNull, reason: bad);
      }
    });

    test('round-trips with the fake server format', () {
      final t = DateTime.utc(2026, 3, 29, 0, 55);
      expect(parseFactoryTimestamp(formatFactoryTimestamp(t)), t);
    });
  });

  test('trend arrows map to the five trends, others to none', () {
    expect(
      [for (var i = 0; i <= 6; i++) trendFromArrow(i)],
      [
        null,
        Trend.fallingFast,
        Trend.falling,
        Trend.flat,
        Trend.rising,
        Trend.risingFast,
        null,
      ],
    );
    expect(trendFromArrow(null), isNull);
  });

  group('mapGraph', () {
    final t0 = DateTime.utc(2026, 11, 30, 17);
    LluMeasurement m(int minutes, double v, {int? arrow}) => LluMeasurement(
      time: t0.add(Duration(minutes: minutes)),
      mgdl: v,
      trendArrow: arrow,
    );

    test('history points and one live value, sorted and in the window', () {
      final graph = LluGraph(
        points: [m(10, 120), m(0, 100), m(5, 110), m(5, 110), m(-5, 90)],
        current: m(12, 125, arrow: 4),
      );
      final readings = mapGraph(
        graph,
        from: t0,
        to: t0.add(const Duration(minutes: 30)),
      );
      expect([for (final r in readings) r.mgdl], [100, 110, 120, 125]);
      expect(readings.last.kind, ReadingKind.live);
      expect(readings.last.trend, Trend.rising);
      expect(readings.first.trend, isNull);
      expect(readings.every((r) => r.source == SourceId.libreLinkUp), isTrue);
      expect(readings.every((r) => r.time.isUtc), isTrue);
    });

    test('the end of the window is exclusive', () {
      final graph = LluGraph(points: [m(0, 100), m(5, 110)]);
      final readings = mapGraph(
        graph,
        from: t0,
        to: t0.add(const Duration(minutes: 5)),
      );
      expect(readings, hasLength(1));
    });

    test('a live value at a history time keeps both kinds', () {
      final graph = LluGraph(points: [m(5, 110)], current: m(5, 111, arrow: 3));
      final readings = mapGraph(
        graph,
        from: t0,
        to: t0.add(const Duration(hours: 1)),
      );
      expect(
        [for (final r in readings) r.kind],
        [ReadingKind.history, ReadingKind.live],
      );
    });

    test('drops values that are not real', () {
      final graph = LluGraph(points: [m(0, 0), m(5, double.nan), m(10, 101)]);
      expect(
        mapGraph(graph, from: t0, to: t0.add(const Duration(hours: 1))),
        hasLength(1),
      );
    });
  });
}
