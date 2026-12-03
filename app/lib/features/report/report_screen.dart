import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:steady_features/steady_features.dart';
import 'package:steady_ui/steady_ui.dart';

import '../shell/page.dart';

/// Share report: pick how many days, see the headline numbers that go in,
/// optionally type a name for the header, and share the PDF.
class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key});

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ReportCubit, ReportState>(
      builder: (context, state) {
        final cubit = context.read<ReportCubit>();
        final t = context.steady;
        final c = t.colors;
        final r = state.report;
        return SteadyPage(
          title: Templates.reportLink,
          bottom: PrimaryButton(
            key: const Key('report.share'),
            label: Templates.reportShare,
            loading: state.sharing,
            onPressed: state.canShare ? cubit.share : null,
          ),
          children: [
            SegmentedPicker<ReportLength>(
              key: const Key('report.period'),
              semanticLabel: Templates.reportPeriodLabel,
              options: [
                for (final l in ReportLength.values) SegmentOption(l, l.label),
              ],
              selected: state.length,
              onChanged: cubit.select,
            ),
            SizedBox(height: t.space.l),
            if (r == null)
              const Padding(
                padding: EdgeInsets.only(top: 48),
                child: LoadingState(),
              )
            else ...[
              Text(
                r.periodLine,
                key: const Key('report.dates'),
                style: t.type.footnote.copyWith(color: c.labelTertiary),
              ),
              if (!r.hasData) ...[
                SizedBox(height: t.space.xl),
                const EmptyState(
                  key: Key('report.empty'),
                  title: Templates.reportTitle,
                  message: Templates.reportNoData,
                ),
              ] else ...[
                GroupedSection(
                  key: const Key('report.numbers'),
                  header: Templates.reportStatsTitle,
                  footer: r.early,
                  children: [
                    for (final s in [
                      r.stats.last,
                      ...r.stats.take(3),
                      r.stats[4],
                    ])
                      GroupedRow(
                        title: s.label,
                        trailing: GroupedValue(s.value),
                      ),
                  ],
                ),
              ],
              GroupedSection(
                header: Templates.reportNameLabel,
                footer: Templates.reportNameNote,
                children: [
                  TextFieldRow(
                    key: const Key('report.name'),
                    controller: _name,
                    placeholder: Templates.reportNameHint,
                    semanticLabel: Templates.reportNameLabel,
                    textInputAction: TextInputAction.done,
                    onChanged: cubit.setName,
                  ),
                ],
              ),
              if (state.shareError != null) ...[
                SizedBox(height: t.space.m),
                ErrorBanner(message: state.shareError!),
              ],
              if (r.hasData) ...[
                SizedBox(height: t.space.l),
                Text(
                  fill(Templates.reportIncludes, {
                    'views': '${ClinicReport.maxViews}',
                  }),
                  style: t.type.footnote.copyWith(color: c.labelTertiary),
                ),
              ],
              SizedBox(height: t.space.xl),
              const Disclaimer(Templates.reportFooter),
            ],
          ],
        );
      },
    );
  }
}
