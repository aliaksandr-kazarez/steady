import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:steady_core/steady_core.dart' show SourceState;
import 'package:steady_features/steady_features.dart';
import 'package:steady_ui/steady_ui.dart' hide SourceState;

/// The catalog's sources as a grouped list, each with its name, tag and
/// description, and a check on the active one.
class SourceList extends StatelessWidget {
  const SourceList({super.key, required this.onTap, this.footer});

  final ValueChanged<SourceRowState> onTap;
  final String? footer;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<SourcesCubit, SourcesState>(
      builder: (context, state) => GroupedSection(
        footer: footer,
        children: [
          for (final row in state.rows)
            GroupedRow(
              key: Key('source.${row.id.value}'),
              title: row.tag == null ? row.name : '${row.name} · ${row.tag}',
              // A source that was never set up says nothing about its
              // state: "Not connected" under every option is noise.
              subtitle: row.active || row.state != SourceState.needsSetup
                  ? '${row.description}\n${row.statusText}'
                  : row.description,
              selected: row.active,
              onTap: () => onTap(row),
              trailing: row.active
                  ? const GroupedCheck(visible: true)
                  : const GroupedChevron(),
            ),
        ],
      ),
    );
  }
}
