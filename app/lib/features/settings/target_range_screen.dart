import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:steady_core/steady_core.dart' show RangeEdge, RangePreset;
import 'package:steady_features/steady_features.dart';
import 'package:steady_ui/steady_ui.dart';

import '../../l10n/gen/app_localizations.dart';
import '../../app/routes.dart';
import '../shell/page.dart';

/// Picks a published range preset or sets custom limits, and shows the
/// goals and source that come with the chosen preset.
class TargetRangeScreen extends StatelessWidget {
  const TargetRangeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.steady;
    final l = AppLocalizations.of(context);
    return BlocBuilder<SettingsCubit, SettingsState>(
      builder: (context, state) {
        final cubit = context.read<SettingsCubit>();
        final range = state.settings.targetRange;
        final preset = state.settings.rangePreset;
        final unit = state.unit;
        final copy = RangeCopy(Formats(unit: unit));
        final goals = copy.goals(preset, range);

        Widget edge(RangeEdge e, String title) => GroupedRow(
          key: Key('range.${e.name}'),
          title: title,
          subtitle: '${unit.format(range.edge(e))} ${unit.label}',
          trailing: StepperControl(
            decrementLabel: '${l.rangeLower} $title',
            incrementLabel: '${l.rangeRaise} $title',
            onDecrement: range.step(e, up: false) == null
                ? null
                : () => cubit.stepEdge(e, up: false),
            onIncrement: range.step(e, up: true) == null
                ? null
                : () => cubit.stepEdge(e, up: true),
          ),
        );

        // The source in one line or two, with an (i) for the full story
        // and the links.
        final source = Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Text(
                RangeCopy.source(preset),
                key: const Key('range.source'),
                style: t.type.footnote.copyWith(color: t.colors.labelTertiary),
              ),
            ),
            InfoButton(
              key: const Key('range.info.source'),
              semanticLabel: l.rangeAboutLabel,
              onPressed: () => context.push(Routes.rangeAbout),
            ),
          ],
        );

        return SteadyPage(
          title: l.rangeTitle,
          children: [
            GroupedSection(
              header: l.rangePresetsHeader,
              children: [
                for (final p in RangePreset.values)
                  GroupedRow(
                    key: Key('range.preset.${p.name}'),
                    title: RangeCopy.name(p),
                    subtitle: copy.summary(p, range),
                    selected: p == preset,
                    trailing: GroupedCheck(visible: p == preset),
                    onTap: () => cubit.choosePreset(p),
                  ),
                // Where the presets come from, always in reach, not only
                // at the end of the goals.
                GroupedRow(
                  key: const Key('range.info'),
                  title: l.rangeAboutLabel,
                  trailing: const GroupedChevron(),
                  onTap: () => context.push(Routes.rangeAbout),
                ),
              ],
            ),
            SizedBox(height: t.space.xxl),
            if (goals.isNotEmpty) ...[
              GroupedSection(
                key: const Key('range.goals'),
                header: l.rangeGoalsHeader,
                children: [
                  for (final g in goals)
                    GroupedRow(title: g.label, trailing: GroupedValue(g.value)),
                ],
              ),
              SizedBox(height: t.space.s),
            ],
            Padding(
              padding: EdgeInsets.only(left: t.space.l),
              child: source,
            ),
            // The limits are set by hand only for a custom range; a preset
            // is a published set.
            if (preset == RangePreset.custom) ...[
              SizedBox(height: t.space.xxl),
              GroupedSection(
                key: const Key('range.limits'),
                header: l.rangeLimitsHeader,
                footer: l.rangeFooter,
                children: [
                  edge(RangeEdge.veryHigh, l.rangeVeryHigh),
                  edge(RangeEdge.high, l.rangeHigh),
                  edge(RangeEdge.low, l.rangeLow),
                  edge(RangeEdge.veryLow, l.rangeVeryLow),
                ],
              ),
            ],
            if (preset != RangePreset.standard) ...[
              SizedBox(height: t.space.xl),
              Align(
                alignment: Alignment.centerLeft,
                child: PlainButton(
                  key: const Key('range.reset'),
                  label: l.rangeReset,
                  onPressed: cubit.resetTargetRange,
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}
