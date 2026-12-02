import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:steady_core/steady_core.dart' show GlucoseUnit;
import 'package:steady_features/steady_features.dart';
import 'package:steady_ui/steady_ui.dart' hide GlucoseUnit;

import '../../app/dependencies.dart';
import '../../app/links.dart';
import '../../app/routes.dart';
import '../../l10n/gen/app_localizations.dart';
import '../shell/page.dart';
import '../sources/source_status_ui.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.steady;
    final l = AppLocalizations.of(context);
    final version = AppScope.of(context).version;
    return BlocBuilder<SettingsCubit, SettingsState>(
      builder: (context, settings) {
        final cubit = context.read<SettingsCubit>();
        return SteadyPage(
          title: l.settingsTitle,
          children: [
            GroupedSection(
              header: l.settingsGlucoseHeader,
              children: [
                GroupedRow(
                  title: l.settingsUnits,
                  trailing: SizedBox(
                    width: 180,
                    child: SegmentedPicker<GlucoseUnit>(
                      key: const Key('settings.units'),
                      semanticLabel: l.settingsUnits,
                      options: [
                        for (final u in GlucoseUnit.values)
                          SegmentOption(u, ShellCopy.unitName(u)),
                      ],
                      selected: settings.unit,
                      onChanged: cubit.setUnit,
                    ),
                  ),
                ),
                GroupedRow(
                  key: const Key('settings.range'),
                  title: l.settingsTargetRange,
                  subtitle: RangeCopy.name(settings.settings.rangePreset),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      GroupedValue(settings.rangeText),
                      const SizedBox(width: 8),
                      const GroupedChevron(),
                    ],
                  ),
                  onTap: () => context.push(Routes.targetRange),
                ),
              ],
            ),
            SizedBox(height: t.space.xxl),
            const _DataSourcesSection(),
            SizedBox(height: t.space.xxl),
            GroupedSection(
              header: l.settingsLearnHeader,
              footer: l.settingsLibraryFooter,
              children: [
                BlocBuilder<LibraryCubit, LibraryState>(
                  builder: (context, library) => GroupedRow(
                    key: const Key('settings.library'),
                    title: l.libraryTitle,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (library.loaded &&
                            !library.failed &&
                            library.total > 0)
                          GroupedValue(library.progressText),
                        const SizedBox(width: 8),
                        const GroupedChevron(),
                      ],
                    ),
                    onTap: () => context.push(Routes.library),
                  ),
                ),
              ],
            ),
            SizedBox(height: t.space.xxl),
            GroupedSection(
              header: l.settingsHelpHeader,
              footer: l.settingsVersion(version),
              children: [
                GroupedRow(
                  key: const Key('settings.diagnostics'),
                  title: l.settingsDiagnostics,
                  trailing: const GroupedChevron(),
                  onTap: () => context.push(Routes.diagnostics),
                ),
                GroupedRow(
                  key: const Key('settings.opensource'),
                  title: OpenSourceCopy.settingsRow,
                  trailing: const GroupedChevron(),
                  onTap: () => context.push(Routes.openSource),
                ),
                GroupedRow(
                  key: const Key('settings.privacy'),
                  title: l.settingsPrivacy,
                  trailing: const GroupedChevron(),
                  onTap: () =>
                      AppScope.of(context).openUrl(SteadyLinks.privacy),
                ),
                GroupedRow(
                  key: const Key('settings.support'),
                  title: l.settingsSupport,
                  trailing: const GroupedChevron(),
                  onTap: () =>
                      AppScope.of(context).openUrl(SteadyLinks.support),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// Data sources: where glucose comes from, and whether steps, workouts and
/// sleep are read from Apple Health or Health Connect, each with its
/// state, plus the way to the system page where health access is changed.
/// The import rows are left out where the phone has no health store.
class _DataSourcesSection extends StatelessWidget {
  const _DataSourcesSection();

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final accessUrl = AppScope.of(context).healthAccessUrl;
    final workouts = context.watch<WorkoutImportCubit>();
    final sleep = context.watch<SleepImportCubit>();
    final steps = context.watch<StepsImportCubit>();
    final imports = <ImportSwitchCubit>[steps, workouts, sleep];
    final store = imports
        .where((c) => c.state.available)
        .map((c) => c.storeName)
        .firstOrNull;
    // A problem with one import is said under the section; otherwise what
    // the section is about.
    final problem = imports
        .where((c) => c.state.available && c.hasProblem)
        .firstOrNull;
    final footer =
        problem?.state.footer ??
        (store == null ? null : DataSourcesCopy.footer(store));
    return BlocBuilder<SourcesCubit, SourcesState>(
      builder: (context, sources) {
        final row = sources.activeRow;
        return GroupedSection(
          key: const Key('settings.data'),
          header: DataSourcesCopy.header,
          footer: footer,
          children: [
            if (row != null)
              // Each row names the kind of data, with where it comes from
              // under it.
              SourceStatusRow(
                key: const Key('settings.source'),
                status: () {
                  final s = uiSourceStatus(row);
                  return SourceStatus(
                    name: DataSourcesCopy.glucose,
                    state: s.state,
                    detail: '${s.name} · ${s.detail}',
                  );
                }(),
                onTap: () => context.push(Routes.sources),
              )
            else
              GroupedRow(
                key: const Key('settings.source'),
                title: l.settingsChooseSource,
                subtitle: l.settingsNoSource,
                trailing: const GroupedChevron(),
                onTap: () => context.push(Routes.sources),
              ),
            if (steps.state.available)
              _ImportRow(
                key: const Key('settings.steps.row'),
                switchKey: const Key('settings.steps'),
                title: StepsImportCopy.title,
                store: steps.storeName,
                view: steps.state,
                onChanged: steps.setEnabled,
              ),
            if (workouts.state.available)
              _ImportRow(
                key: const Key('settings.workouts.row'),
                switchKey: const Key('settings.workouts'),
                title: WorkoutImportCopy.title,
                store: workouts.storeName,
                view: workouts.state,
                onChanged: workouts.setEnabled,
              ),
            if (sleep.state.available)
              _ImportRow(
                key: const Key('settings.sleep.row'),
                switchKey: const Key('settings.sleep'),
                title: SleepImportCopy.title,
                store: sleep.storeName,
                view: sleep.state,
                onChanged: sleep.setEnabled,
              ),
            if (store != null && accessUrl != null)
              GroupedRow(
                key: const Key('settings.health_access'),
                title: DataSourcesCopy.manageAccess(store),
                subtitle: DataSourcesCopy.manageAccessDetail,
                trailing: const GroupedChevron(),
                onTap: () => AppScope.of(context).openUrl(accessUrl),
              ),
          ],
        );
      },
    );
  }
}

/// One import switch: what it reads and from where.
class _ImportRow extends StatelessWidget {
  const _ImportRow({
    super.key,
    required this.switchKey,
    required this.title,
    required this.store,
    required this.view,
    required this.onChanged,
  });

  final Key switchKey;
  final String title;
  final String store;
  final WorkoutImportView view;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return GroupedRow(
      title: title,
      subtitle: store,
      trailing: view.busy
          ? const CupertinoActivityIndicator()
          : Semantics(
              label: title,
              child: CupertinoSwitch(
                key: switchKey,
                value: view.enabled,
                onChanged: view.loaded ? onChanged : null,
              ),
            ),
    );
  }
}
