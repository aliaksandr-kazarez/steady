import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:steady_ui/src/chart/monotone.dart';

void main() {
  test('two points give a straight line', () {
    final m = monotoneTangents([0, 10], [100, 150]);
    expect(m, [5, 5]);
    expect(hermite(0, 100, m[0], 10, 150, m[1], 4), closeTo(120, 1e-9));
  });

  test('fewer than two points have no slope', () {
    expect(monotoneTangents([], []), isEmpty);
    expect(monotoneTangents([3], [120]), [0]);
  });

  test('a peak and a dip get flat tangents', () {
    final m = monotoneTangents([0, 1, 2, 3, 4], [100, 180, 120, 90, 140]);
    expect(m[1], 0);
    expect(m[3], 0);
  });

  test('a flat run stays exactly flat', () {
    final xs = <double>[0, 5, 10, 15, 20];
    final ys = <double>[100, 110, 110, 110, 190];
    final m = monotoneTangents(xs, ys);
    expect(m[1], 0);
    expect(m[2], 0);
    expect(m[3], 0);
    for (var x = 5.0; x <= 15; x += 0.25) {
      final i = x < 10 ? 1 : 2;
      expect(
        hermite(xs[i], ys[i], m[i], xs[i + 1], ys[i + 1], m[i + 1], x),
        closeTo(110, 1e-9),
      );
    }
  });

  test('passes through every point and never overshoots (random data)', () {
    for (var seed = 0; seed < 200; seed++) {
      final rnd = Random(seed);
      final n = 2 + rnd.nextInt(60);
      final xs = <double>[], ys = <double>[];
      var x = 0.0;
      for (var i = 0; i < n; i++) {
        // Uneven spacing and, now and then, a sharp jump or a repeat.
        x += 0.2 + rnd.nextDouble() * (rnd.nextInt(8) == 0 ? 40 : 5);
        xs.add(x);
        final roll = rnd.nextInt(10);
        ys.add(
          roll == 0 && ys.isNotEmpty
              ? ys.last
              : 40 + rnd.nextDouble() * (roll == 1 ? 360 : 120),
        );
      }
      final m = monotoneTangents(xs, ys);
      for (var i = 0; i < n - 1; i++) {
        final lo = min(ys[i], ys[i + 1]), hi = max(ys[i], ys[i + 1]);
        double at(double t) => hermite(
          xs[i],
          ys[i],
          m[i],
          xs[i + 1],
          ys[i + 1],
          m[i + 1],
          xs[i] + (xs[i + 1] - xs[i]) * t,
        );
        expect(at(0), closeTo(ys[i], 1e-9));
        expect(at(1), closeTo(ys[i + 1], 1e-9));
        var previous = at(0);
        for (var k = 1; k <= 40; k++) {
          final v = at(k / 40);
          expect(
            v,
            inInclusiveRange(lo - 1e-7, hi + 1e-7),
            reason: 'seed $seed, interval $i overshoots',
          );
          // Monotone inside the interval: no wiggle between readings.
          if (ys[i + 1] >= ys[i]) {
            expect(v, greaterThanOrEqualTo(previous - 1e-7));
          } else {
            expect(v, lessThanOrEqualTo(previous + 1e-7));
          }
          previous = v;
        }
      }
    }
  });
}
