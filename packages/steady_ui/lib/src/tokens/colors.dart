import 'package:flutter/widgets.dart';

import '../models/ui_models.dart';

/// Color tokens. Widgets read colors only from here, never hardcode them.
@immutable
class SteadyColors {
  const SteadyColors({
    required this.background,
    required this.surface,
    required this.surfaceRaised,
    required this.labelPrimary,
    required this.labelSecondary,
    required this.labelTertiary,
    required this.labelQuaternary,
    required this.separator,
    required this.fillControl,
    required this.fillSelected,
    required this.selectedShadow,
    required this.tint,
    required this.onTint,
    required this.tabBar,
    required this.activity,
    required this.sleep,
    required this.live,
    required this.inRangeAccent,
    required this.glucoseVeryLow,
    required this.glucoseLow,
    required this.glucoseInRange,
    required this.glucoseHigh,
    required this.glucoseVeryHigh,
    required this.spikeFill,
    required this.rangeBandFill,
    required this.rangeBandEdge,
    required this.gridLine,
    required this.eventLine,
  });

  final Color background;
  final Color surface;
  final Color surfaceRaised;
  final Color labelPrimary;
  final Color labelSecondary;
  final Color labelTertiary;
  final Color labelQuaternary;
  final Color separator;
  final Color fillControl;
  final Color fillSelected;

  /// Shadow under a selected segment; transparent in dark mode.
  final Color selectedShadow;
  final Color tint;
  final Color onTint;
  final Color tabBar;
  final Color activity;

  /// Time asleep: shading on the chart and its dot in lists.
  final Color sleep;
  final Color live;

  /// Time in range where it is shown as an amount (the in-range part of
  /// a bar, the score ring, the glow behind an in-range reading). The
  /// glucose line itself stays ink.
  final Color inRangeAccent;
  final Color glucoseVeryLow;
  final Color glucoseLow;
  final Color glucoseInRange;
  final Color glucoseHigh;
  final Color glucoseVeryHigh;
  final Color spikeFill;
  final Color rangeBandFill;
  final Color rangeBandEdge;
  final Color gridLine;
  final Color eventLine;

  static const dark = SteadyColors(
    background: Color(0xFF000000),
    surface: Color(0xFF1C1C1E),
    surfaceRaised: Color(0xFF2C2C2E),
    labelPrimary: Color(0xFFF5F5F7),
    labelSecondary: Color(0xFFAEAEB2),
    labelTertiary: Color(0xFF8E8E93),
    labelQuaternary: Color(0xFF636366),
    separator: Color(0x24FFFFFF),
    fillControl: Color(0x3D767680),
    fillSelected: Color(0xFF545458),
    selectedShadow: Color(0x00000000),
    tint: Color(0xFF0A84FF),
    onTint: Color(0xFFFFFFFF),
    tabBar: Color(0xEB161618),
    activity: Color(0xFF64D2FF),
    sleep: Color(0xFF7D7AFF),
    live: Color(0xFF3DD6A3),
    inRangeAccent: Color(0xFF3DD6A3),
    glucoseVeryLow: Color(0xFFC7281E),
    glucoseLow: Color(0xFFFF6961),
    glucoseInRange: Color(0xFFF5F5F7),
    glucoseHigh: Color(0xFFFFB340),
    glucoseVeryHigh: Color(0xFFD9822B),
    spikeFill: Color(0x12FFFFFF),
    rangeBandFill: Color(0x09FFFFFF),
    rangeBandEdge: Color(0x2EFFFFFF),
    gridLine: Color(0x0FFFFFFF),
    eventLine: Color(0x59FFFFFF),
  );

  static const light = SteadyColors(
    background: Color(0xFFFFFFFF),
    surface: Color(0xFFF2F2F7),
    surfaceRaised: Color(0xFFFFFFFF),
    labelPrimary: Color(0xFF000000),
    labelSecondary: Color(0xFF3C3C43),
    labelTertiary: Color(0xFF6C6C70),
    labelQuaternary: Color(0xFFC7C7CC),
    separator: Color(0x2E3C3C43),
    fillControl: Color(0x1F767680),
    fillSelected: Color(0xFFFFFFFF),
    selectedShadow: Color(0x1F000000),
    tint: Color(0xFF007AFF),
    onTint: Color(0xFFFFFFFF),
    tabBar: Color(0xF0F9F9F9),
    activity: Color(0xFF0071A4),
    sleep: Color(0xFF5856D6),
    live: Color(0xFF168A62),
    inRangeAccent: Color(0xFF168A62),
    glucoseVeryLow: Color(0xFFA3000F),
    glucoseLow: Color(0xFFD70015),
    glucoseInRange: Color(0xFF000000),
    glucoseHigh: Color(0xFFC96A00),
    glucoseVeryHigh: Color(0xFF8F4A00),
    spikeFill: Color(0x0F000000),
    rangeBandFill: Color(0x09000000),
    rangeBandEdge: Color(0x38000000),
    gridLine: Color(0x0F000000),
    eventLine: Color(0x4D000000),
  );

  /// The color of a band where it is shown as an amount: like [forBand],
  /// but in range is [inRangeAccent] instead of ink.
  Color forBandAmount(GlucoseBand band) =>
      band == GlucoseBand.inRange ? inRangeAccent : forBand(band);

  /// The color that encodes a glucose band.
  Color forBand(GlucoseBand band) => switch (band) {
    GlucoseBand.veryLow => glucoseVeryLow,
    GlucoseBand.low => glucoseLow,
    GlucoseBand.inRange => glucoseInRange,
    GlucoseBand.high => glucoseHigh,
    GlucoseBand.veryHigh => glucoseVeryHigh,
  };

  SteadyColors lerp(SteadyColors other, double t) {
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return SteadyColors(
      background: l(background, other.background),
      surface: l(surface, other.surface),
      surfaceRaised: l(surfaceRaised, other.surfaceRaised),
      labelPrimary: l(labelPrimary, other.labelPrimary),
      labelSecondary: l(labelSecondary, other.labelSecondary),
      labelTertiary: l(labelTertiary, other.labelTertiary),
      labelQuaternary: l(labelQuaternary, other.labelQuaternary),
      separator: l(separator, other.separator),
      fillControl: l(fillControl, other.fillControl),
      fillSelected: l(fillSelected, other.fillSelected),
      selectedShadow: l(selectedShadow, other.selectedShadow),
      tint: l(tint, other.tint),
      onTint: l(onTint, other.onTint),
      tabBar: l(tabBar, other.tabBar),
      activity: l(activity, other.activity),
      sleep: l(sleep, other.sleep),
      live: l(live, other.live),
      inRangeAccent: l(inRangeAccent, other.inRangeAccent),
      glucoseVeryLow: l(glucoseVeryLow, other.glucoseVeryLow),
      glucoseLow: l(glucoseLow, other.glucoseLow),
      glucoseInRange: l(glucoseInRange, other.glucoseInRange),
      glucoseHigh: l(glucoseHigh, other.glucoseHigh),
      glucoseVeryHigh: l(glucoseVeryHigh, other.glucoseVeryHigh),
      spikeFill: l(spikeFill, other.spikeFill),
      rangeBandFill: l(rangeBandFill, other.rangeBandFill),
      rangeBandEdge: l(rangeBandEdge, other.rangeBandEdge),
      gridLine: l(gridLine, other.gridLine),
      eventLine: l(eventLine, other.eventLine),
    );
  }
}
