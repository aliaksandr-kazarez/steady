import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:steady_features/steady_features.dart';
import 'package:steady_ui/steady_ui.dart';

import '../../app/dependencies.dart';
import '../../l10n/gen/app_localizations.dart';
import '../shell/page.dart';

/// Opened from the (i) on the target range screen: where the presets
/// come from, in more words, with links to the publications. Laid out
/// like a read.
class RangeAboutScreen extends StatelessWidget {
  const RangeAboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.steady;
    final l = AppLocalizations.of(context);
    final unit = context.select((SettingsCubit c) => c.state.unit);
    final detail = RangeCopy(Formats(unit: unit)).detail();
    return SteadyPage(
      key: const Key('range.about'),
      title: detail.title,
      children: [
        for (final p in detail.paragraphs)
          Padding(
            padding: EdgeInsets.only(bottom: t.space.l),
            child: Text(
              p,
              style: t.type.body.copyWith(
                color: t.colors.labelPrimary,
                height: 1.45,
              ),
            ),
          ),
        SectionHeader(l.snackBasedOn),
        for (final s in detail.links)
          Pressable(
            key: Key('range.link.${s.url}'),
            onTap: () => AppScope.of(context).openUrl(Uri.parse(s.url)),
            semanticLabel: '${s.label}, ${l.snackOpenLink}',
            excludeChildSemantics: true,
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: t.space.s),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.label,
                    style: t.type.subhead.copyWith(color: t.colors.tint),
                  ),
                  Text(
                    s.url,
                    style: t.type.caption.copyWith(
                      fontWeight: FontWeight.w400,
                      letterSpacing: 0,
                      color: t.colors.labelTertiary,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
