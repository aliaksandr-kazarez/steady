import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../chart/monotone.dart';
import '../theme.dart';

/// A quiet raised surface that groups related content, in the inset
/// grouped style of iOS: one step lighter than the ground, rounded, no
/// shadow and no border. Children are split by hairlines.
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.children,
    this.padding = const EdgeInsets.symmetric(horizontal: 16),
    this.dividers = true,
  });

  final List<Widget> children;

  /// Around each child. The hairlines start at its left edge.
  final EdgeInsets padding;
  final bool dividers;

  @override
  Widget build(BuildContext context) {
    final t = context.steady;
    final c = t.colors;
    return ClipRRect(
      borderRadius: BorderRadius.circular(t.radii.panel),
      child: ColoredBox(
        color: c.surface,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0 && dividers)
                Padding(
                  padding: EdgeInsets.only(left: padding.left),
                  child: SizedBox(
                    height: t.radii.hairline,
                    child: ColoredBox(color: c.separator),
                  ),
                ),
              Padding(padding: padding, child: children[i]),
            ],
          ],
        ),
      ),
    );
  }
}

/// A soft wash of [color] that fades down and out from the top of a
/// screen, behind its content. It carries the state of the page (for
/// example the band of the current reading) without a filled shape.
class GlowBackdrop extends StatelessWidget {
  const GlowBackdrop({
    super.key,
    required this.color,
    this.height = 440,
    this.neutral = false,
  });

  final Color color;
  final double height;

  /// A grey wash for pages without a reading: fainter in light mode,
  /// where grey on white would read as a smudge.
  final bool neutral;

  @override
  Widget build(BuildContext context) {
    final t = context.steady;
    final dark = t.brightness == Brightness.dark;
    final strength = neutral ? (dark ? 0.16 : 0.06) : (dark ? 0.22 : 0.14);
    return IgnorePointer(
      child: ExcludeSemantics(
        child: AnimatedContainer(
          duration: t.motion.live,
          curve: t.motion.liveCurve,
          height: height,
          decoration: BoxDecoration(
            gradient: RadialGradient(
              // Ends inside the box on every side that shows, so there is
              // no edge where it stops.
              center: const Alignment(-0.6, -1),
              radius: 0.98,
              colors: [
                color.withValues(alpha: strength),
                color.withValues(alpha: strength * 0.35),
                color.withValues(alpha: 0),
              ],
              stops: const [0, 0.45, 1],
            ),
          ),
        ),
      ),
    );
  }
}

/// A thin ring filled clockwise to [value] (0 to 1) around [child], for a
/// score out of a hundred. A null [value] draws the empty track.
class ScoreRing extends StatelessWidget {
  const ScoreRing({
    super.key,
    required this.value,
    required this.child,
    this.size = 52,
    this.strokeWidth = 3.5,
  });

  final double? value;
  final Widget child;
  final double size;
  final double strokeWidth;

  @override
  Widget build(BuildContext context) {
    final c = context.steady.colors;
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _RingPainter(
          value: value?.clamp(0.0, 1.0),
          track: c.fillControl,
          fill: c.inRangeAccent,
          strokeWidth: strokeWidth,
        ),
        child: Center(child: child),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.value,
    required this.track,
    required this.fill,
    required this.strokeWidth,
  });

  final double? value;
  final Color track;
  final Color fill;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(strokeWidth / 2);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..color = track;
    canvas.drawArc(rect, 0, math.pi * 2, false, p);
    final v = value;
    if (v == null || v <= 0) return;
    canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * v, false, p..color = fill);
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.value != value ||
      old.track != track ||
      old.fill != fill ||
      old.strokeWidth != strokeWidth;
}

/// A made-up day of glucose, drawn the way the app draws real ones: the
/// target band, a thin line that turns amber above it, a soft fill and the
/// now dot. Decorative, for first-run screens; it shows no numbers.
class SampleCurve extends StatelessWidget {
  const SampleCurve({super.key, this.height = 180});

  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.steady.colors;
    return ExcludeSemantics(
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(
          painter: _SampleCurvePainter(
            ink: c.labelPrimary,
            high: c.glucoseHigh,
            bandFill: c.rangeBandFill,
            bandEdge: c.rangeBandEdge,
            background: c.background,
          ),
        ),
      ),
    );
  }
}

class _SampleCurvePainter extends CustomPainter {
  _SampleCurvePainter({
    required this.ink,
    required this.high,
    required this.bandFill,
    required this.bandEdge,
    required this.background,
  });

  final Color ink;
  final Color high;
  final Color bandFill;
  final Color bandEdge;
  final Color background;

  /// Heights of the sample day, 0 (bottom) to 1 (top); the band runs from
  /// [_bandLow] to [_bandHigh].
  static const _points = [
    0.38, 0.34, 0.31, 0.30, 0.32, 0.36, 0.52, 0.80, 0.86, 0.66, //
    0.48, 0.42, 0.40, 0.47, 0.62, 0.64, 0.52, 0.44, 0.41, 0.43,
    0.58, 0.72, 0.68, 0.55, 0.47, 0.44,
  ];
  static const _bandLow = 0.18;
  static const _bandHigh = 0.70;

  @override
  void paint(Canvas canvas, Size size) {
    double yOf(double v) => size.height * (1 - v);
    final yHigh = yOf(_bandHigh), yLow = yOf(_bandLow);
    canvas.drawRect(
      Rect.fromLTRB(0, yHigh, size.width, yLow),
      Paint()..color = bandFill,
    );
    final edge = Paint()
      ..strokeWidth = 1
      ..color = bandEdge;
    for (final y in [yHigh, yLow]) {
      for (var x = 0.0; x < size.width; x += 6) {
        canvas.drawLine(Offset(x, y), Offset(x + 2, y), edge);
      }
    }

    final right = size.width - 10;
    final xs = [
      for (var i = 0; i < _points.length; i++) right * i / (_points.length - 1),
    ];
    final ys = [for (final v in _points) yOf(v)];
    final m = monotoneTangents(xs, ys);
    final line = Path()..moveTo(xs[0], ys[0]);
    for (var i = 0; i < xs.length - 1; i++) {
      final third = (xs[i + 1] - xs[i]) / 3;
      line.cubicTo(
        xs[i] + third,
        ys[i] + m[i] * third,
        xs[i + 1] - third,
        ys[i + 1] - m[i + 1] * third,
        xs[i + 1],
        ys[i + 1],
      );
    }
    final area = Path.from(line)
      ..lineTo(xs.last, size.height)
      ..lineTo(xs.first, size.height)
      ..close();
    canvas.drawPath(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [ink.withValues(alpha: 0.14), ink.withValues(alpha: 0)],
        ).createShader(Offset.zero & size),
    );
    for (final (zone, color) in [
      (Rect.fromLTRB(0, 0, size.width, yHigh), high),
      (Rect.fromLTRB(0, yHigh, size.width, size.height), ink),
    ]) {
      canvas.save();
      canvas.clipRect(zone, doAntiAlias: false);
      canvas.drawPath(
        line,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = color,
      );
      canvas.restore();
    }
    final now = Offset(xs.last, ys.last);
    canvas.drawCircle(now, 9, Paint()..color = ink.withValues(alpha: 0.15));
    canvas.drawCircle(now, 4, Paint()..color = ink);
  }

  @override
  bool shouldRepaint(_SampleCurvePainter old) =>
      old.ink != ink ||
      old.high != high ||
      old.bandFill != bandFill ||
      old.bandEdge != bandEdge;
}

/// One line of a [LicenseLabel]: a license, how many components use it
/// and their share, all preformatted ("MIT", "38", "18%").
@immutable
class LicenseLabelRow {
  const LicenseLabelRow({
    required this.name,
    required this.count,
    required this.share,
  });

  final String name;
  final String count;
  final String share;
}

/// The open-source "nutrition label": a title, a summary line, then each
/// license with its count and share between heavy rules, like the facts
/// panel on food packaging, drawn in the quiet surface of a [Panel].
class LicenseLabel extends StatelessWidget {
  const LicenseLabel({
    super.key,
    required this.title,
    required this.summary,
    required this.columnLeft,
    required this.columnRight,
    required this.rows,
    this.footer,
  });

  /// E.g. "Open-source facts".
  final String title;

  /// E.g. "214 components · 8 licenses".
  final String summary;

  /// Small headings over the rows, e.g. "License" and "Share".
  final String columnLeft;
  final String columnRight;
  final List<LicenseLabelRow> rows;

  /// A last line under the closing rule, e.g. the app's own license.
  final String? footer;

  @override
  Widget build(BuildContext context) {
    final t = context.steady;
    final c = t.colors;
    final tabular = t.type.body.copyWith(
      color: c.labelSecondary,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    Widget rule(double height) => Padding(
      padding: EdgeInsets.symmetric(vertical: t.space.xs),
      child: SizedBox(
        height: height,
        child: ColoredBox(color: c.labelPrimary),
      ),
    );
    Widget hairline() => SizedBox(
      height: t.radii.hairline,
      child: ColoredBox(color: c.separator),
    );
    return Semantics(
      container: true,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(t.radii.panel),
        child: ColoredBox(
          color: c.surface,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              t.space.l,
              t.space.l,
              t.space.l,
              t.space.m,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: t.type.title2.copyWith(
                    color: c.labelPrimary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(height: t.space.xxs),
                Text(
                  summary,
                  style: t.type.subhead.copyWith(color: c.labelSecondary),
                ),
                rule(6),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        columnLeft,
                        style: t.type.caption.copyWith(color: c.labelTertiary),
                      ),
                    ),
                    Text(
                      columnRight,
                      style: t.type.caption.copyWith(color: c.labelTertiary),
                    ),
                  ],
                ),
                SizedBox(height: t.space.xxs),
                rule(2),
                for (var i = 0; i < rows.length; i++) ...[
                  if (i > 0) hairline(),
                  MergeSemantics(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: t.space.s),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Expanded(
                            child: Text(
                              rows[i].name,
                              style: t.type.body.copyWith(
                                color: c.labelPrimary,
                              ),
                            ),
                          ),
                          Text(rows[i].count, style: tabular),
                          SizedBox(width: t.space.m),
                          ConstrainedBox(
                            constraints: const BoxConstraints(minWidth: 48),
                            child: Text(
                              rows[i].share,
                              textAlign: TextAlign.right,
                              style: t.type.body.copyWith(
                                color: c.labelPrimary,
                                fontWeight: FontWeight.w700,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                rule(6),
                if (footer case final f?)
                  Text(
                    f,
                    style: t.type.footnote.copyWith(color: c.labelSecondary),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
