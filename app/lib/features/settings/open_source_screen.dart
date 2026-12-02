import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:steady_features/steady_features.dart';
import 'package:steady_ui/steady_ui.dart';

import '../../app/dependencies.dart';
import '../../app/links.dart';
import '../../app/routes.dart';
import '../shell/page.dart';

/// Settings > Open-source software: the "nutrition label" of what the app
/// is built from (each license and how many components use it), then
/// every component A to Z with its license. Tapping one shows the text.
class OpenSourceScreen extends StatelessWidget {
  const OpenSourceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.steady;
    return BlocBuilder<OpenSourceCubit, OpenSourceState>(
      builder: (context, state) {
        final catalog = state.catalog;
        return SteadyPage(
          title: OpenSourceCopy.title,
          children: [
            BodyText(OpenSourceCopy.intro),
            SizedBox(height: t.space.l),
            if (!state.loaded)
              const LoadingState()
            else if (catalog == null)
              const EmptyState(
                key: Key('opensource.failed'),
                title: OpenSourceCopy.failed,
                message: OpenSourceCopy.failedBody,
              )
            else ...[
              LicenseLabel(
                key: const Key('opensource.label'),
                title: OpenSourceCopy.labelTitle,
                summary:
                    '${OpenSourceCopy.components(catalog.total)} · '
                    '${OpenSourceCopy.licenses(catalog.shares.length)}',
                columnLeft: OpenSourceCopy.columnLicense,
                columnRight: OpenSourceCopy.columnShare,
                rows: [
                  for (final s in catalog.shares)
                    LicenseLabelRow(
                      name: s.kind.label,
                      count: '${s.count}',
                      share: OpenSourceCopy.percent(s.count, catalog.total),
                    ),
                ],
                footer: OpenSourceCopy.labelFooter,
              ),
              SizedBox(height: t.space.xxl),
              GroupedSection(
                header: OpenSourceCopy.steadyName,
                footer: OpenSourceCopy.contentNote,
                children: [
                  GroupedRow(
                    key: const Key('opensource.steady'),
                    title: OpenSourceCopy.steadySource,
                    trailing: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        GroupedValue(OpenSourceCopy.steadyLicense),
                        SizedBox(width: 8),
                        GroupedChevron(),
                      ],
                    ),
                    onTap: () =>
                        AppScope.of(context).openUrl(SteadyLinks.source),
                  ),
                ],
              ),
              SizedBox(height: t.space.xxl),
              GroupedSection(
                key: const Key('opensource.list'),
                header: OpenSourceCopy.componentsHeader,
                children: [
                  for (final p in catalog.packages)
                    GroupedRow(
                      key: Key('opensource.package.${p.name}'),
                      title: p.name,
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          GroupedValue(p.kind.label),
                          const SizedBox(width: 8),
                          const GroupedChevron(),
                        ],
                      ),
                      onTap: () =>
                          context.push(Routes.openSourcePackage(p.name)),
                    ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}

/// One component: its license and the full text of every notice for it.
class OpenSourcePackageScreen extends StatelessWidget {
  const OpenSourcePackageScreen({super.key, required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final t = context.steady;
    return BlocBuilder<OpenSourceCubit, OpenSourceState>(
      builder: (context, state) {
        final package = state.catalog?.byName(name);
        return SteadyPage(
          title: name,
          children: [
            if (!state.loaded)
              const LoadingState()
            else if (package == null)
              const EmptyState(
                key: Key('opensource.missing'),
                title: OpenSourceCopy.failed,
                message: OpenSourceCopy.failedBody,
              )
            else ...[
              Text(
                package.kind.label,
                key: const Key('opensource.kind'),
                style: t.type.headline.copyWith(color: t.colors.labelPrimary),
              ),
              if (package.alsoKinds.isNotEmpty) ...[
                SizedBox(height: t.space.xxs),
                Text(
                  OpenSourceCopy.also(package.alsoKinds),
                  style: t.type.subhead.copyWith(
                    color: t.colors.labelSecondary,
                  ),
                ),
              ],
              for (final text in package.texts) ...[
                SizedBox(height: t.space.l),
                Panel(
                  padding: EdgeInsets.all(t.space.l),
                  children: [
                    Text(
                      text,
                      style: t.type.footnote.copyWith(
                        color: t.colors.labelSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ],
        );
      },
    );
  }
}
