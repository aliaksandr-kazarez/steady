import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:steady_core/steady_core.dart' show SourceState;
import 'package:steady_features/steady_features.dart';
import 'package:steady_ui/steady_ui.dart' hide SourceState;

import '../../app/routes.dart';
import '../../l10n/gen/app_localizations.dart';
import '../shell/page.dart';
import 'source_list.dart';

/// Pick the glucose source. A connected source becomes active on tap; any
/// other runs its setup first.
class SourcesScreen extends StatelessWidget {
  const SourcesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.steady;
    final l = AppLocalizations.of(context);
    final cubit = context.read<SourcesCubit>();
    return SteadyPage(
      title: l.sourcesScreenTitle,
      children: [
        SourceList(
          footer: l.sourcesFooter,
          onTap: (row) {
            if (row.active) return;
            if (row.state == SourceState.connected) {
              cubit.activate(row.id);
            } else {
              context.push(Routes.sourceSetup(row.id.value));
            }
          },
        ),
        BlocBuilder<SourcesCubit, SourcesState>(
          builder: (context, state) {
            final active = state.activeRow;
            if (active == null) return const SizedBox.shrink();
            return Padding(
              padding: EdgeInsets.only(top: t.space.xl),
              child: Align(
                alignment: Alignment.centerLeft,
                child: PlainButton(
                  key: const Key('sources.disconnect'),
                  label: '${l.sourcesDisconnect} ${active.name}',
                  onPressed: () => cubit.disconnect(active.id),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}
