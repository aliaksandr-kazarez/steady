import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:steady_features/steady_features.dart';
import 'package:steady_ui/steady_ui.dart';

import '../learn/read_suggestion.dart';
import '../shell/page.dart';

/// One week on a page, Monday to Sunday, with a pager and a Share PDF
/// button. The PDF holds the same text as the page.
class WeeklySummaryScreen extends StatelessWidget {
  const WeeklySummaryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<WeeklySummaryCubit, WeeklyState>(
      builder: (context, state) {
        final cubit = context.read<WeeklySummaryCubit>();
        final t = context.steady;
        final c = t.colors;
        final r = state.report;
        return SteadyPage(
          title: Templates.weeklyTitle,
          bottom: PrimaryButton(
            key: const Key('weekly.share'),
            label: Templates.weeklyShare,
            loading: state.sharing,
            onPressed: state.loading ? null : cubit.share,
          ),
          children: [
            if (r == null)
              const Padding(
                padding: EdgeInsets.only(top: 48),
                child: LoadingState(),
              )
            else ...[
              DayPager(
                key: const Key('weekly.pager'),
                dateLine: r.dateLine,
                dayName: r.heading,
                previousLabel: Templates.weeklyPrevious,
                nextLabel: Templates.weeklyNext,
                onPrevious: cubit.canPrevious ? cubit.previous : null,
                onNext: state.canNext ? cubit.next : null,
              ),
              SizedBox(height: t.space.s),
              Text(
                [?r.soFar, r.unitNote].join(' '),
                style: t.type.footnote.copyWith(color: c.labelTertiary),
              ),
              if (state.shareError != null) ...[
                SizedBox(height: t.space.m),
                ErrorBanner(message: state.shareError!),
              ],
              GroupedSection(
                key: const Key('weekly.rows'),
                header: r.numbersTitle,
                children: [
                  for (final row in r.rows)
                    GroupedRow(
                      title: row.label,
                      subtitle: row.note,
                      trailing: GroupedValue(row.value),
                    ),
                ],
              ),
              if (r.patterns.isNotEmpty) ...[
                SectionHeader(r.patternsTitle),
                for (final p in r.patterns)
                  PatternRow(title: p.title, subtitle: p.body),
              ],
              ReadSuggestionRow(
                place: 'weekly',
                triggers: const [ReadTrigger.weeklySummary],
                fallback: false,
                padding: EdgeInsets.only(top: t.space.xl),
              ),
              SizedBox(height: t.space.xl),
              Disclaimer(r.footer),
            ],
          ],
        );
      },
    );
  }
}
