import 'package:flutter/widgets.dart';

import '../models/ui_models.dart';
import '../theme.dart';
import '../tokens/typography.dart';
import 'icons.dart';

/// The hero reading: large light numeral, trend and unit, and a status line
/// with the source's state.
class GlucoseReadoutView extends StatelessWidget {
  const GlucoseReadoutView({
    super.key,
    required this.readout,
    this.status,
    this.statusPrefix,
    this.showTrend = true,
    this.dimmed,
  });

  final GlucoseReadout readout;
  final SourceStatus? status;

  /// Words before the source on the status line, e.g. "In range".
  final String? statusPrefix;

  /// False leaves out the trend arrow, for a reading picked on the chart
  /// whose label is its time. The row keeps its height.
  final bool showTrend;

  /// Whether the numeral is dimmed. By default it is whenever the source
  /// is not connected.
  final bool? dimmed;

  bool get _stale =>
      dimmed ?? (status != null && status!.state != SourceState.connected);

  @override
  Widget build(BuildContext context) {
    final t = context.steady;
    final c = t.colors;
    final numeralColor = _stale ? c.labelTertiary : c.forBand(readout.band);
    final heroScaler = MediaQuery.textScalerOf(context)
        .clamp(maxScaleFactor: SteadyType.heroMaxScale);
    final spoken = [
      'Glucose ${readout.value} ${readout.unitLabel}, ${readout.trendLabel}',
      if (status != null)
        [
          ?statusPrefix,
          status!.name,
          status!.detail,
        ].where((s) => s.isNotEmpty).join(', '),
    ].join('. ');

    return Semantics(
      container: true,
      label: spoken,
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  readout.value,
                  textScaler: heroScaler,
                  style: t.type.glucoseHero.copyWith(color: numeralColor),
                ),
                SizedBox(width: t.space.m),
                Padding(
                  padding: EdgeInsets.only(bottom: t.space.xs),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (showTrend) ...[
                            TrendArrowIcon(
                              readout.trend,
                              color: _stale ? c.labelTertiary : c.labelPrimary,
                            ),
                            SizedBox(width: t.space.xs),
                          ],
                          Text(
                            readout.trendLabel,
                            style: t.type.subhead.copyWith(
                              color: _stale ? c.labelTertiary : c.labelPrimary,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: t.space.xs),
                      Text(
                        readout.unitLabel,
                        style: t.type.footnote.copyWith(color: c.labelTertiary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (status != null) ...[
              SizedBox(height: t.space.m),
              SourceStatusLine(status: status!, prefix: statusPrefix),
            ],
          ],
        ),
      ),
    );
  }
}

/// "● In range · Apple Health · 2 min ago" style line.
class SourceStatusLine extends StatelessWidget {
  const SourceStatusLine({super.key, required this.status, this.prefix});

  final SourceStatus status;

  /// Optional leading words, e.g. "In range".
  final String? prefix;

  @override
  Widget build(BuildContext context) {
    final t = context.steady;
    final c = t.colors;
    final dot = switch (status.state) {
      SourceState.connected => c.live,
      SourceState.error => c.glucoseLow,
      SourceState.stale => c.glucoseHigh,
      SourceState.connecting || SourceState.needsSetup => c.labelTertiary,
    };
    final text = [
      ?prefix,
      status.name,
      status.detail,
    ].where((s) => s.isNotEmpty).join(' · ');
    return Row(
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
        ),
        SizedBox(width: t.space.s - 2),
        Flexible(
          child: Text(
            text,
            style: t.type.footnote.copyWith(color: c.labelTertiary),
          ),
        ),
      ],
    );
  }
}

/// One plain-language sentence from logic, under the readout or a chart.
class InsightSentence extends StatelessWidget {
  const InsightSentence(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final t = context.steady;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 340),
      child: Text(
        text,
        style: t.type.subhead.copyWith(
          color: t.colors.labelSecondary,
          height: 1.45,
        ),
      ),
    );
  }
}
