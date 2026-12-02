import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:steady_ui/steady_ui.dart';

double _lum(Color c) {
  double ch(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
}

double contrast(Color a, Color b) {
  final x = _lum(a), y = _lum(b);
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

void main() {
  for (final (name, c) in [
    ('dark', SteadyColors.dark),
    ('light', SteadyColors.light),
  ]) {
    group(name, () {
      test('text colors pass 4.5:1 on background and surface', () {
        for (final fg in [c.labelPrimary, c.labelSecondary, c.labelTertiary]) {
          expect(contrast(fg, c.background), greaterThanOrEqualTo(4.5));
          expect(contrast(fg, c.surface), greaterThanOrEqualTo(4.5));
        }
      });

      test('high and low glucose colors are readable on background', () {
        for (final fg in [c.glucoseHigh, c.glucoseLow, c.tint]) {
          expect(contrast(fg, c.background), greaterThanOrEqualTo(3));
        }
      });

      test('adjacent glucose bands differ in lightness', () {
        expect(
          (_lum(c.glucoseHigh) - _lum(c.glucoseVeryHigh)).abs(),
          greaterThan(0.05),
        );
        expect(
          (_lum(c.glucoseLow) - _lum(c.glucoseVeryLow)).abs(),
          greaterThan(0.05),
        );
      });

      test('forBand maps every band', () {
        expect(c.forBand(GlucoseBand.inRange), c.glucoseInRange);
        expect(c.forBand(GlucoseBand.high), c.glucoseHigh);
        expect(c.forBand(GlucoseBand.veryLow), c.glucoseVeryLow);
      });
    });
  }

  test('lerp endpoints match the inputs', () {
    final d = SteadyThemeData.dark(), l = SteadyThemeData.light();
    expect(d.lerp(l, 0).colors.background, d.colors.background);
    expect(d.lerp(l, 1).colors.background, l.colors.background);
  });

  test('cupertino theme carries brightness and tint', () {
    final d = SteadyThemeData.dark().cupertino;
    expect(d.brightness, Brightness.dark);
    expect(d.primaryColor, SteadyColors.dark.tint);
  });
}
