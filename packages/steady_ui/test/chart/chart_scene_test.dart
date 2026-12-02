import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:steady_ui/src/chart/chart_scene.dart';
import 'package:steady_ui/steady_ui.dart';

final _t0 = DateTime.utc(2026, 11, 30, 8);

ChartPoint _p(int minute, double mgdl, {double? min, double? max}) =>
    ChartPoint(
      time: _t0.add(Duration(minutes: minute)),
      mgdl: mgdl,
      bucketMin: min,
      bucketMax: max,
    );

ChartScene _scene(ChartSeries series, {int hours = 3}) => ChartScene.build(
  series: series,
  band: const RangeBand(),
  window: TimeWindow(_t0, _t0.add(Duration(hours: hours))),
  size: const Size(390, 220),
  gutter: 30,
);

void main() {
  group('geometry', () {
    test('plot area leaves room for labels', () {
      final plot = _scene(ChartSeries.empty).geometry.plot;
      expect(plot, const Rect.fromLTRB(0, 18, 360, 194));
    });

    test('maps time and glucose linearly, clamping to the scale', () {
      final geo = _scene(ChartSeries.empty).geometry;
      expect(geo.xOf(_t0), 0);
      expect(geo.xOf(_t0.add(const Duration(minutes: 90))), 180);
      expect(geo.xOf(_t0.add(const Duration(hours: 3))), 360);
      expect(geo.yOf(40), 194);
      expect(geo.yOf(220), 18);
      expect(geo.yOf(130), 106);
      expect(geo.yOf(20), 194);
      expect(geo.yOf(900), 18);
    });

    test('the scale grows only when the data needs it', () {
      double top(double v, {double? max}) => ChartGeometry.yMaxFor(
        ChartSeries([
          [_p(0, 100), _p(5, v, max: max)],
        ]),
      );
      // The usual band fills the plot; a peak keeps some air above it.
      expect(ChartGeometry.yMaxFor(ChartSeries.empty), 220);
      expect(top(210), 220);
      expect(top(211), 260);
      expect(top(250), 260);
      expect(top(251), 300);
      expect(top(320), 400);
      expect(top(401), 500);
      expect(top(120, max: 310), 400);
    });
  });

  group('shading of a rise', () {
    // 100, up to 160 at 0:30, back to 100 at 1:30, then flat. 2 px a minute.
    final points = _scene(
      ChartSeries([
        [_p(0, 100), _p(30, 160), _p(60, 130), _p(90, 100), _p(120, 100)],
      ]),
    ).points;

    test('runs on to where the curve is back at the baseline', () {
      // The rise was counted as over at 0:40 (x 80); the curve is back at
      // 100 at 1:30 (x 180).
      expect(spikeFillEnd(points, 80, 100), 180);
      // A baseline between two readings: where the line between them
      // crosses it. 130 at x 120 to 100 at x 180 passes 115 at x 150.
      expect(spikeFillEnd(points, 80, 115), 150);
    });

    test('never ends before the rise does', () {
      expect(spikeFillEnd(points, 200, 100), 200);
      expect(spikeFillEnd(points, 170, 115), 170);
    });

    test('a curve that has not come back yet is shaded to its end', () {
      expect(spikeFillEnd(points.sublist(0, 3), 80, 100), 120);
      expect(spikeFillEnd(const [], 80, 100), 80);
    });
  });

  group('scene', () {
    test('keeps every point, in order, at its own position', () {
      final series = ChartSeries([
        [_p(0, 100), _p(5, 120), _p(10, 190)],
        [_p(60, 90), _p(65, 60)],
      ]);
      final scene = _scene(series);
      expect(
        scene.points.map((p) => p.point),
        series.segments.expand((s) => s),
      );
      for (final p in scene.points) {
        expect(p.x, scene.geometry.xOf(p.point.time));
        expect(p.y, scene.geometry.yOf(p.point.mgdl));
      }
    });

    test('the line passes through every reading and stays between '
        'neighbours', () {
      final series = ChartSeries([
        [
          _p(0, 100),
          _p(5, 100),
          _p(10, 190),
          _p(15, 191),
          _p(20, 70),
          _p(60, 75),
        ],
      ]);
      final scene = _scene(series);
      final metric = scene.line.computeMetrics().single;
      // Walk the drawn path: every sample must lie between the readings on
      // either side of it.
      final pts = scene.points;
      var seg = 0;
      for (var d = 0.0; d <= metric.length; d += 0.25) {
        final pos = metric.getTangentForOffset(d)!.position;
        while (seg < pts.length - 2 && pos.dx > pts[seg + 1].x) {
          seg++;
        }
        final a = pts[seg].y, b = pts[seg + 1].y;
        expect(
          pos.dy,
          inInclusiveRange((a < b ? a : b) - 0.01, (a > b ? a : b) + 0.01),
        );
      }
      // And the path's bounds reach the extreme readings exactly.
      final bounds = scene.line.getBounds();
      expect(bounds.top, closeTo(scene.geometry.yOf(191), 0.01));
      expect(bounds.bottom, closeTo(scene.geometry.yOf(70), 0.01));
    });

    test('segments are separate contours, so gaps stay empty', () {
      final scene = _scene(
        ChartSeries([
          [_p(0, 100), _p(5, 120)],
          [_p(60, 90), _p(65, 95)],
          [_p(120, 150)],
        ]),
      );
      expect(scene.line.computeMetrics().length, 3);
    });

    test('finds the peak and the newest reading in view', () {
      final scene = _scene(
        ChartSeries([
          [_p(-5, 250), _p(0, 100), _p(30, 187), _p(60, 120), _p(185, 240)],
        ]),
      );
      expect(scene.peak!.point.mgdl, 187);
      expect(scene.latest!.point.mgdl, 120);
      expect(_scene(ChartSeries.empty).peak, isNull);
      expect(_scene(ChartSeries.empty).latest, isNull);
    });

    test('nearest picks the closest reading within reach', () {
      final scene = _scene(
        ChartSeries([
          [_p(0, 100), _p(30, 187), _p(60, 120)],
        ]),
      );
      expect(scene.nearest(0)!.point.mgdl, 100);
      expect(scene.nearest(55)!.point.mgdl, 187);
      expect(scene.nearest(90), isNull);
      expect(scene.nearest(131)!.point.mgdl, 120);
      expect(scene.nearest(134), isNull);
      expect(scene.nearest(200), isNull);
    });

    test('a wide downsampled column gets an extent stroke, a narrow one '
        'does not', () {
      final wide = _scene(
        ChartSeries([
          [_p(0, 100, min: 90, max: 140), _p(5, 120)],
        ]),
      );
      final narrow = _scene(
        ChartSeries([
          [_p(0, 100, min: 96, max: 104), _p(5, 120)],
        ]),
      );
      expect(wide.extents.computeMetrics().length, 1);
      expect(narrow.extents.computeMetrics(), isEmpty);
    });
  });

  group('chartTicks', () {
    List<int> hours(int from, int to) => chartTicks(
      TimeWindow(DateTime(2026, 11, 30, from), DateTime(2026, 11, 30, to)),
    ).map((t) => t.difference(DateTime(2026, 11, 30)).inHours).toList();

    test('step follows the window length', () {
      expect(hours(6, 9), [6, 7, 8, 9]);
      expect(hours(6, 12), [6, 8, 10, 12]);
      expect(hours(8, 20), [9, 12, 15, 18]);
      expect(hours(0, 24), [0, 6, 12, 18, 24]);
    });

    test('ticks sit on whole hours when the window does not', () {
      final ticks = chartTicks(
        TimeWindow(
          DateTime(2026, 11, 30, 6, 26),
          DateTime(2026, 11, 30, 9, 26),
        ),
      );
      expect(ticks.map((t) => (t.hour, t.minute)), [(7, 0), (8, 0), (9, 0)]);
    });

    test('a window across midnight keeps going into the next day', () {
      final ticks = chartTicks(
        TimeWindow(DateTime(2026, 11, 30, 20), DateTime(2026, 12, 1, 8)),
      );
      expect(ticks.map((t) => t.hour), [21, 0, 3, 6]);
    });

    test('a window given in UTC gets ticks on local whole hours', () {
      // Instants in the core are UTC; the labels show local time.
      final ticks = chartTicks(
        TimeWindow(
          DateTime(2026, 11, 30, 6, 26).toUtc(),
          DateTime(2026, 11, 30, 9, 26).toUtc(),
        ),
      );
      expect(ticks.every((t) => !t.isUtc), isTrue);
      expect(ticks.map((t) => (t.hour, t.minute)), [(7, 0), (8, 0), (9, 0)]);
    });

    test('an empty window has no ticks', () {
      expect(chartTicks(TimeWindow(_t0, _t0)), isEmpty);
    });
  });
}
