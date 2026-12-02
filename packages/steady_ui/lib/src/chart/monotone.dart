import 'dart:math' as math;
import 'dart:typed_data';

/// Monotone cubic interpolation (Fritsch and Carlson, 1980).
///
/// The curve passes through every point and, between two neighbouring
/// points, never leaves the range of their two values. So a glucose line
/// drawn with it shows no peak or dip that was not measured.
///
/// Returns the slope of the curve at each point. [xs] must strictly
/// increase.
Float64List monotoneTangents(List<double> xs, List<double> ys) {
  final n = xs.length;
  assert(ys.length == n);
  final m = Float64List(n);
  if (n < 2) return m;
  if (n == 2) {
    m[0] = m[1] = (ys[1] - ys[0]) / (xs[1] - xs[0]);
    return m;
  }
  final h = Float64List(n - 1);
  final d = Float64List(n - 1);
  for (var i = 0; i < n - 1; i++) {
    h[i] = xs[i + 1] - xs[i];
    assert(h[i] > 0, 'xs must strictly increase');
    d[i] = (ys[i + 1] - ys[i]) / h[i];
  }
  m[0] = d[0];
  m[n - 1] = d[n - 2];
  for (var i = 1; i < n - 1; i++) {
    // A local extremum gets a flat tangent; otherwise the slope of the
    // parabola through the three points.
    m[i] = d[i - 1] * d[i] <= 0
        ? 0
        : (h[i] * d[i - 1] + h[i - 1] * d[i]) / (h[i - 1] + h[i]);
  }
  for (var i = 0; i < n - 1; i++) {
    if (d[i] == 0) {
      m[i] = 0;
      m[i + 1] = 0;
      continue;
    }
    final a = m[i] / d[i], b = m[i + 1] / d[i];
    if (a < 0) m[i] = 0;
    if (b < 0) m[i + 1] = 0;
    final s = a * a + b * b;
    if (a >= 0 && b >= 0 && s > 9) {
      final t = 3 / math.sqrt(s);
      m[i] = t * a * d[i];
      m[i + 1] = t * b * d[i];
    }
  }
  return m;
}

/// The value at [x] of the cubic that runs from ([x0], [y0]) with slope
/// [m0] to ([x1], [y1]) with slope [m1].
///
/// This is the curve a cubic Bézier draws when its control points sit a
/// third of the way along at those slopes, which is how the chart builds
/// its path.
double hermite(
  double x0,
  double y0,
  double m0,
  double x1,
  double y1,
  double m1,
  double x,
) {
  final h = x1 - x0;
  final t = (x - x0) / h;
  final t2 = t * t, t3 = t2 * t;
  return (2 * t3 - 3 * t2 + 1) * y0 +
      (t3 - 2 * t2 + t) * h * m0 +
      (-2 * t3 + 3 * t2) * y1 +
      (t3 - t2) * h * m1;
}
