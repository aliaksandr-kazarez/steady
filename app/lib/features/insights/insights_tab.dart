import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:steady_features/steady_features.dart';
import 'package:steady_ui/steady_ui.dart';

import '../../app/routes.dart';
import '../../l10n/gen/app_localizations.dart';
import '../shell/page.dart';
import '../learn/read_suggestion.dart';
import 'metric_info_sheet.dart';

/// The Insights tab: a period switch, time in range with its legend, the
/// metric strip, then what this person's data shows (patterns), the
/// typical day and overnight, a read, and the reports to share.
/// Everything shown comes formatted from [InsightsCubit].
class InsightsTab extends StatelessWidget {
  const InsightsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return BlocBuilder<InsightsCubit, InsightsState>(
      builder: (context, state) {
        final cubit = context.read<InsightsCubit>();
        final view = state.view;
        return SteadyPage(
          title: l.tabInsightsTitle,
          showBack: false,
          children: [
            SegmentedPicker<InsightsPeriod>(
              key: const Key('insights.period'),
              semanticLabel: Templates.insightsPeriod,
              options: [
                for (final p in InsightsPeriod.values)
                  SegmentOption(p, p.label),
              ],
              selected: state.period,
              onChanged: cubit.select,
            ),
            if (view == null)
              const Padding(
                padding: EdgeInsets.only(top: 48),
                child: LoadingState(),
              )
            else if (!view.hasData)
              ..._empty(context, view)
            else
              ..._content(context, view),
          ],
        );
      },
    );
  }

  List<Widget> _empty(BuildContext context, InsightsView view) => [
    const SizedBox(height: 24),
    EmptyState(
      key: const Key('insights.empty'),
      title: AppLocalizations.of(context).tabInsightsTitle,
      message: view.basis,
    ),
    // Something to read while the numbers are not there yet.
    const ReadSuggestionRow(
      place: 'insights',
      triggers: [ReadTrigger.noData, ReadTrigger.firstWeek],
      padding: EdgeInsets.only(top: 16),
    ),
    const SizedBox(height: 16),
    _reportLinks(context),
    const SizedBox(height: 16),
    Disclaimer(view.footer),
  ];

  List<Widget> _content(BuildContext context, InsightsView view) {
    final t = context.steady;
    final c = t.colors;
    final tir = view.timeInRange;
    final legend = t.type.caption.copyWith(
      fontWeight: FontWeight.w400,
      letterSpacing: 0,
      color: c.labelTertiary,
    );
    void info(InsightsMetric m) => showMetricInfo(context, view.info(m));
    return [
      SizedBox(height: t.space.xxl - 2),
      Pressable(
        key: const Key('insights.tir'),
        minSize: 0,
        onTap: () => info(InsightsMetric.timeInRange),
        semanticLabel: '${view.timeInRangeSemantics}. ${Templates.tileHint}',
        excludeChildSemantics: true,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.end,
          runSpacing: t.space.xs,
          children: [
            Text.rich(
              TextSpan(
                text: view.timeInRangeValue,
                children: [
                  TextSpan(
                    text: ' %',
                    style: t.type.title2.copyWith(
                      fontWeight: FontWeight.w300,
                      color: c.labelSecondary,
                    ),
                  ),
                ],
              ),
              style: t.type.statLarge.copyWith(color: c.labelPrimary),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                view.rangeCaption,
                style: t.type.footnote.copyWith(color: c.labelTertiary),
              ),
            ),
          ],
        ),
      ),
      SizedBox(height: t.space.m + 2),
      TimeInRangeBar(
        semanticLabel: view.timeInRangeSemantics,
        breakdown: TimeInRangeBreakdown(
          veryLow: tir.veryLow,
          low: tir.low,
          inRange: tir.inRange,
          high: tir.high,
          veryHigh: tir.veryHigh,
        ),
      ),
      SizedBox(height: t.space.s + 2),
      _Legend(view.legend, style: legend),
      if (view.rangeGoal != null) ...[
        SizedBox(height: t.space.s),
        Text(view.rangeGoal!, key: const Key('insights.goal'), style: legend),
      ],
      if (view.earlyEstimate != null) ...[
        SizedBox(height: t.space.m),
        Text(
          view.earlyEstimate!,
          key: const Key('insights.early'),
          style: t.type.footnote.copyWith(color: c.labelTertiary),
        ),
      ],
      SizedBox(height: t.space.l + 2),
      Panel(
        children: [
          MetricStrip(
            framed: false,
            tiles: [
              for (final m in view.metrics)
                MetricTile(value: m.value, suffix: m.suffix, label: m.label),
            ],
            tileKeys: [
              for (final m in view.metrics)
                Key('insights.metric.${m.metric.name}'),
            ],
            tapHint: Templates.tileHint,
            onTileTap: (i) => info(view.metrics[i].metric),
          ),
        ],
      ),
      const SectionHeader(Templates.sectionPatterns),
      if (view.patterns.isEmpty)
        const InsightSentence(Templates.patternsNone)
      else
        Panel(
          children: [
            for (final (i, p) in view.patterns.indexed)
              PatternRow(
                key: Key('insights.pattern.$i'),
                title: p.title,
                subtitle: p.body,
                framed: false,
              ),
          ],
        ),
      const SectionHeader(Templates.sectionTypicalDay),
      if (view.hasAgp)
        AgpChart(
          key: const Key('insights.agp'),
          percentiles: AgpPercentiles([
            for (final b in view.agp)
              AgpBucket(
                minuteOfDay: b.minuteOfDay,
                p5: b.p5,
                p25: b.p25,
                p50: b.p50,
                p75: b.p75,
                p95: b.p95,
              ),
          ]),
          band: RangeBand(low: view.range.low, high: view.range.high),
          bandLabels: view.agpBandLabels,
          timeLabels: view.agpTimeLabels,
          semanticLabel: view.agpSemantics,
        )
      else
        const InsightSentence(Templates.typicalDayNone),
      const SectionHeader(Templates.sectionOvernight),
      InsightSentence(
        view.overnight ?? Templates.overnightNone,
        key: const Key('insights.overnight'),
      ),
      ReadSuggestionRow(
        place: 'insights',
        triggers: view.readTriggers,
        padding: EdgeInsets.only(top: t.space.l),
      ),
      SizedBox(height: t.space.m),
      _reportLinks(context),
      SizedBox(height: t.space.l),
      Disclaimer('${view.basis} ${view.footer}'),
    ];
  }

  Widget _reportLinks(BuildContext context) => Panel(
    children: [
      LinkRow(
        key: const Key('insights.report'),
        title: Templates.reportLink,
        subtitle: Templates.reportLinkBody,
        framed: false,
        onTap: () => context.push(Routes.insightsReport),
      ),
      LinkRow(
        key: const Key('insights.weekly'),
        title: Templates.weeklyLink,
        subtitle: Templates.weeklyLinkBody,
        framed: false,
        onTap: () => context.push(Routes.insightsWeek),
      ),
    ],
  );
}

/// The shares outside the range under the bar, each with the colour of its
/// part of the bar: below the range on the left, above it on the right,
/// where those parts of the bar are. [shares] is very low, low, high, very
/// high, as [InsightsView.legend] gives them.
class _Legend extends StatelessWidget {
  const _Legend(this.shares, {required this.style});

  final List<String> shares;
  final TextStyle style;

  static const _bands = [
    GlucoseBand.veryLow,
    GlucoseBand.low,
    GlucoseBand.high,
    GlucoseBand.veryHigh,
  ];

  @override
  Widget build(BuildContext context) {
    final t = context.steady;
    final c = t.colors;
    Widget entry(int i) => Row(
      key: Key('insights.legend.${_bands[i].name}'),
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            color: c.forBandAmount(_bands[i]),
            shape: BoxShape.circle,
          ),
        ),
        SizedBox(width: t.space.xs + 1),
        Text(shares[i], style: style),
      ],
    );
    Widget group(List<int> items, WrapAlignment alignment) => Wrap(
      alignment: alignment,
      spacing: t.space.m,
      runSpacing: t.space.xxs,
      children: [for (final i in items) entry(i)],
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: group(const [0, 1], WrapAlignment.start)),
        SizedBox(width: t.space.m),
        Expanded(child: group(const [2, 3], WrapAlignment.end)),
      ],
    );
  }
}
