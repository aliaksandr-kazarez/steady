import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:steady_ui/gallery.dart';
import 'package:steady_ui/src/chart/chart_catalog.dart';
import 'package:steady_ui/steady_ui.dart';

import '../helpers.dart';

final _t0 = DateTime(2026, 11, 30, 8);
final _window = TimeWindow(_t0, _t0.add(const Duration(hours: 3)));
final _labels = sampleChartLabels('Glucose, last 3 hours. Now 120, steady.');

DateTime _at(int minute) => _t0.add(Duration(minutes: minute));

ChartSeries _line(double Function(int minute) value, {int step = 5}) =>
    ChartSeries([
      [
        for (var m = 0; m <= 180; m += step)
          ChartPoint(time: _at(m), mgdl: value(m)),
      ],
    ]);

/// The chart alone, 358 x 220 inside the catalog frame's 16 px padding, so
/// its plot area is x 0..328 and y 18..194 in chart coordinates.
Future<void> _pump(
  WidgetTester tester,
  ChartSeries series, {
  SteadyThemeData? theme,
  List<ChartEvent> events = const [],
  ValueChanged<DateTime?>? onScrub,
  ValueChanged<String>? onEventTap,
  ValueChanged<Duration>? onPan,
  TimeWindow? window,
  GlucoseChartLabels? labels,
}) => pumpThemed(
  tester,
  SizedBox(
    height: 220,
    child: RepaintBoundary(
      child: GlucoseChart(
        series: series,
        window: window ?? _window,
        labels: labels ?? _labels,
        events: events,
        onScrub: onScrub,
        onEventTap: onEventTap,
        onPan: onPan,
      ),
    ),
  ),
  theme: theme,
  height: 244,
);

Offset _chartPoint(WidgetTester tester, double x, double y) =>
    tester.getTopLeft(find.byType(GlucoseChart)) + Offset(x, y);

/// Plot coordinates for the default 3 h window in a 358 px wide chart.
double _x(int minute) => minute / 180 * 328;

/// Where [mgdl] is drawn when the scale's top is [top] (220 unless the
/// data needs more).
double _y(double mgdl, [double top = 220]) =>
    194 - (mgdl - 40) / (top - 40) * 176;

Future<Color> _pixel(WidgetTester tester, double x, double y) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find
        .ancestor(
          of: find.byType(GlucoseChart),
          matching: find.byType(RepaintBoundary),
        )
        .first,
  );
  late ByteData bytes;
  await tester.runAsync(() async {
    final ui.Image image = await boundary.toImage();
    bytes = (await image.toByteData())!;
    image.dispose();
  });
  final width = boundary.size.width.round();
  final height = boundary.size.height.round();
  Color read(int px, int py) {
    final i = (py.clamp(0, height - 1) * width + px.clamp(0, width - 1)) * 4;
    return Color.fromARGB(
      bytes.getUint8(i + 3),
      bytes.getUint8(i),
      bytes.getUint8(i + 1),
      bytes.getUint8(i + 2),
    );
  }

  // A thin anti-aliased line rarely covers one exact pixel fully, so take
  // the most strongly inked pixel of the 3 x 3 around the spot.
  final ground = read(0, 0);
  var best = ground;
  for (var dy = -1; dy <= 1; dy++) {
    for (var dx = -1; dx <= 1; dx++) {
      final c = read(x.floor() + dx, y.floor() + dy);
      if (_distance(c, ground) > _distance(best, ground)) best = c;
    }
  }
  return best;
}

double _distance(Color a, Color b) =>
    ((a.r - b.r).abs() + (a.g - b.g).abs() + (a.b - b.b).abs()) * 255;

void main() {
  final colors = SteadyThemeData.dark().colors;

  group('line colour', () {
    testWidgets('in range is ink, above is amber, below is red', (
      tester,
    ) async {
      await _pump(tester, _line((_) => 120));
      expect(
        _distance(await _pixel(tester, 160, _y(120)), colors.glucoseInRange),
        lessThan(40),
      );
      await _pump(tester, _line((_) => 220));
      expect(
        _distance(await _pixel(tester, 160, _y(220, 260)), colors.glucoseHigh),
        lessThan(40),
      );
      await _pump(tester, _line((_) => 55));
      expect(
        _distance(await _pixel(tester, 160, _y(55)), colors.glucoseLow),
        lessThan(40),
      );
    });

    testWidgets('changes exactly where the curve crosses a limit', (
      tester,
    ) async {
      // A straight climb from 40 to 260 across the window: it is at
      // x = 328 * (v - 40) / 220 for value v.
      await _pump(tester, _line((m) => 40 + 220 * m / 180));
      double xOf(double v) => 328 * (v - 40) / 220;
      Future<Color> at(double v) => _pixel(tester, xOf(v), _y(v, 300));

      expect(_distance(await at(64), colors.glucoseLow), lessThan(60));
      expect(_distance(await at(76), colors.glucoseInRange), lessThan(60));
      expect(_distance(await at(174), colors.glucoseInRange), lessThan(60));
      expect(_distance(await at(186), colors.glucoseHigh), lessThan(60));
    });
  });

  group('scrub', () {
    testWidgets('reports the reading under the finger, then null', (
      tester,
    ) async {
      final seen = <DateTime?>[];
      await _pump(tester, _line((m) => 100.0 + m), onScrub: seen.add);
      final gesture = await tester.startGesture(
        _chartPoint(tester, _x(60) + 2, 100),
      );
      await tester.pump(const Duration(milliseconds: 600)); // long press
      expect(seen, [_at(60)]);

      await gesture.moveBy(Offset(_x(15), 0));
      await tester.pump();
      expect(seen.last, _at(75));

      // Dragging past the right edge stays on the newest reading.
      await gesture.moveBy(const Offset(400, 0));
      await tester.pump();
      expect(seen.last, _at(180));

      await gesture.up();
      await tester.pump();
      expect(seen.last, isNull);
    });

    testWidgets('a horizontal drag scrubs without a long press', (
      tester,
    ) async {
      final seen = <DateTime?>[];
      await _pump(tester, _line((m) => 100.0 + m), onScrub: seen.add);
      await tester.dragFrom(
        _chartPoint(tester, _x(30), 100),
        Offset(_x(60), 0),
      );
      await tester.pump();
      expect(seen.whereType<DateTime>(), isNotEmpty);
      expect(seen.whereType<DateTime>().last, _at(90));
      expect(seen.last, isNull);
    });

    testWidgets('does not rebuild the line or repaint the static layer', (
      tester,
    ) async {
      await _pump(tester, _line((m) => 100.0 + m, step: 1));
      final builds = GlucoseChart.debugSceneBuilds;
      final paints = GlucoseChart.debugStaticPaints;

      final gesture = await tester.startGesture(
        _chartPoint(tester, _x(20), 100),
      );
      await tester.pump(const Duration(milliseconds: 600));
      for (var i = 0; i < 40; i++) {
        await gesture.moveBy(const Offset(6, 0));
        await tester.pump();
      }
      await gesture.up();
      await tester.pump();

      expect(GlucoseChart.debugSceneBuilds, builds);
      expect(GlucoseChart.debugStaticPaints, paints);
    });

    testWidgets('a parent rebuild with equal data reuses the scene', (
      tester,
    ) async {
      await _pump(tester, _line((m) => 100.0 + m));
      final builds = GlucoseChart.debugSceneBuilds;
      final paints = GlucoseChart.debugStaticPaints;
      // New but equal objects, as a Cubit would emit.
      await _pump(tester, _line((m) => 100.0 + m));
      expect(GlucoseChart.debugSceneBuilds, builds);
      expect(GlucoseChart.debugStaticPaints, paints);

      await _pump(tester, _line((m) => 101.0 + m));
      expect(GlucoseChart.debugSceneBuilds, builds + 1);
      expect(GlucoseChart.debugStaticPaints, paints + 1);
    });

    testWidgets('ticks once per five-minute step on one-minute data', (
      tester,
    ) async {
      var ticks = 0;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'HapticFeedback.vibrate') ticks++;
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final seen = <DateTime?>[];
      await _pump(tester, _line((m) => 100.0 + m, step: 1), onScrub: seen.add);
      final gesture = await tester.startGesture(
        _chartPoint(tester, _x(60), 100),
      );
      await tester.pump(const Duration(milliseconds: 600));
      // The long press itself ticks too; count from here.
      ticks = 0;
      seen.clear();
      // 20 minutes in one-minute moves.
      for (var i = 0; i < 20; i++) {
        await gesture.moveBy(Offset(_x(1), 0));
        await tester.pump();
      }
      await gesture.up();
      expect(seen.whereType<DateTime>().length, greaterThanOrEqualTo(18));
      expect(ticks, inInclusiveRange(3, 5));
    });

    testWidgets('over a gap shows no reading', (tester) async {
      final seen = <DateTime?>[];
      await _pump(
        tester,
        ChartSeries([
          [
            ChartPoint(time: _at(0), mgdl: 100),
            ChartPoint(time: _at(5), mgdl: 105),
          ],
          [
            ChartPoint(time: _at(170), mgdl: 120),
            ChartPoint(time: _at(175), mgdl: 125),
          ],
        ]),
        onScrub: seen.add,
      );
      final gesture = await tester.startGesture(
        _chartPoint(tester, _x(90), 100),
      );
      await tester.pump(const Duration(milliseconds: 600));
      expect(seen, isEmpty);
      await gesture.moveBy(Offset(_x(80), 0));
      await tester.pump();
      expect(seen, [_at(170)]);
      await gesture.up();
    });
  });

  group('pan', () {
    /// A chart whose parent moves the window as it is dragged.
    Future<List<Duration>> pumpPannable(WidgetTester tester) async {
      var window = _window;
      final pans = <Duration>[];
      await pumpThemed(
        tester,
        StatefulBuilder(
          builder: (context, setState) => SizedBox(
            height: 220,
            child: GlucoseChart(
              series: _line((m) => 100.0 + m),
              window: window,
              labels: _labels,
              onPan: (d) {
                pans.add(d);
                setState(
                  () => window = TimeWindow(
                    window.start.subtract(d),
                    window.end.subtract(d),
                  ),
                );
              },
            ),
          ),
        ),
        height: 244,
      );
      return pans;
    }

    testWidgets('a drag moves the window instead of reading values', (
      tester,
    ) async {
      final pans = <Duration>[];
      final seen = <DateTime?>[];
      await _pump(
        tester,
        _line((m) => 100.0 + m),
        onPan: pans.add,
        onScrub: seen.add,
      );
      // A drag to the right pulls older readings in: back in time.
      await tester.dragFrom(
        _chartPoint(tester, _x(30), 100),
        Offset(_x(60), 0),
      );
      await tester.pump();
      final total = pans.fold(Duration.zero, (a, b) => a + b);
      // The plot is 328 px for 3 hours; the slop eats a little.
      expect(total.inMinutes, inInclusiveRange(48, 60));
      expect(pans.every((d) => d > Duration.zero), isTrue);
      expect(seen, isEmpty);

      pans.clear();
      await tester.dragFrom(
        _chartPoint(tester, _x(120), 100),
        Offset(-_x(30), 0),
      );
      await tester.pump();
      expect(pans, isNotEmpty);
      expect(pans.every((d) => d < Duration.zero), isTrue);
    });

    testWidgets('press and hold reads a value, then follows the finger', (
      tester,
    ) async {
      final pans = <Duration>[];
      final seen = <DateTime?>[];
      await _pump(
        tester,
        _line((m) => 100.0 + m),
        onPan: pans.add,
        onScrub: seen.add,
      );
      final gesture = await tester.startGesture(
        _chartPoint(tester, _x(60) + 2, 100),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(seen, isEmpty);
      await tester.pump(GlucoseChart.scrubHold);
      expect(seen, [_at(60)]);
      await gesture.moveBy(Offset(_x(15), 0));
      await tester.pump();
      expect(seen.last, _at(75));
      await gesture.up();
      await tester.pump();
      expect(seen.last, isNull);
      expect(pans, isEmpty);
    });

    testWidgets('a flick keeps moving and slows to a stop', (tester) async {
      final pans = await pumpPannable(tester);
      await tester.flingFrom(
        _chartPoint(tester, _x(30), 100),
        const Offset(120, 0),
        1500,
      );
      final dragged = pans.length;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(pans.length, greaterThan(dragged));
      expect(pans.skip(dragged).every((d) => d > Duration.zero), isTrue);
      await tester.pumpAndSettle();
      final settled = pans.length;
      await tester.pump(const Duration(seconds: 1));
      expect(pans.length, settled);
    });

    testWidgets('a flick stops where the parent stops moving', (tester) async {
      // This parent never moves the window: an end was reached.
      final pans = <Duration>[];
      await _pump(tester, _line((m) => 100.0 + m), onPan: pans.add);
      await tester.flingFrom(
        _chartPoint(tester, _x(30), 100),
        const Offset(120, 0),
        1500,
      );
      final dragged = pans.length;
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(pans.length - dragged, lessThanOrEqualTo(2));
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('a touch stops the coasting', (tester) async {
      await pumpPannable(tester);
      await tester.flingFrom(
        _chartPoint(tester, _x(30), 100),
        const Offset(120, 0),
        1500,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.hasRunningAnimations, isTrue);
      final gesture = await tester.startGesture(_chartPoint(tester, 100, 100));
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse);
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 400));
    });

    testWidgets('with reduced motion a flick does not coast', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final pans = await pumpPannable(tester);
      await tester.flingFrom(
        _chartPoint(tester, _x(30), 100),
        const Offset(120, 0),
        1500,
      );
      final dragged = pans.length;
      await tester.pump(const Duration(milliseconds: 100));
      expect(pans.length, dragged);
      expect(tester.hasRunningAnimations, isFalse);
    });
  });

  group('events', () {
    final events = [
      ChartEvent(
        id: 'breakfast',
        time: _at(30),
        kind: EventKind.meal,
        label: 'Oatmeal',
      ),
      ChartEvent(
        id: 'walk',
        time: _at(100),
        end: _at(140),
        kind: EventKind.activity,
        label: 'Walk',
      ),
    ];

    testWidgets('a tap near a meal line or on an activity reports its id', (
      tester,
    ) async {
      final tapped = <String>[];
      await _pump(
        tester,
        _line((_) => 120),
        events: events,
        onEventTap: tapped.add,
      );
      await tester.tapAt(_chartPoint(tester, _x(30) + 10, 60));
      await tester.tapAt(_chartPoint(tester, _x(120), 190));
      await tester.tapAt(_chartPoint(tester, _x(70), 60)); // nothing there
      expect(tapped, ['breakfast', 'walk']);
    });

    testWidgets('a meal line is drawn in the event colour', (tester) async {
      await _pump(tester, _line((_) => 120), events: events);
      final onLine = await _pixel(tester, _x(30), 40);
      final beside = await _pixel(tester, _x(30) + 12, 40);
      expect(_distance(onLine, beside), greaterThan(40));
    });
  });

  testWidgets('speaks the summary from logic', (tester) async {
    await _pump(tester, _line((_) => 120));
    expect(
      find.bySemanticsLabel('Glucose, last 3 hours. Now 120, steady.'),
      findsOneWidget,
    );
  });

  testWidgets('uses the labels it is given, never its own formatting', (
    tester,
  ) async {
    final asked = <double>[];
    await _pump(
      tester,
      _line((m) => m == 90 ? 187 : 120),
      labels: GlucoseChartLabels(
        value: (v) {
          asked.add(v);
          return (v / 18.016).toStringAsFixed(1);
        },
        time: (t) => '${t.hour}h',
        summary: 'Glucose in mmol/L',
      ),
    );
    // Band limits and the peak, in mg/dL as given.
    expect(asked.toSet(), {70, 180, 187});
  });

  testWidgets('an empty series and a zero-size box do not throw', (
    tester,
  ) async {
    await _pump(tester, ChartSeries.empty);
    expect(tester.takeException(), isNull);
    await pumpThemed(
      tester,
      SizedBox(
        width: 0,
        height: 0,
        child: GlucoseChart(
          series: _line((_) => 120),
          window: _window,
          labels: _labels,
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('light theme draws the in-range line in dark ink', (
    tester,
  ) async {
    final light = SteadyThemeData.light();
    await _pump(tester, _line((_) => 120), theme: light);
    expect(
      _distance(
        await _pixel(tester, 160, _y(120)),
        light.colors.glucoseInRange,
      ),
      lessThan(40),
    );
    expect(find.byType(CatalogFrame), findsOneWidget);
  });
}
