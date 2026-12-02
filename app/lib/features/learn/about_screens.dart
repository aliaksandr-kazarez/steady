import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:steady_features/steady_features.dart';
import 'package:steady_ui/steady_ui.dart';

import '../../app/dependencies.dart';
import '../../app/routes.dart';
import '../../l10n/gen/app_localizations.dart';
import 'snack_screen.dart';

/// Marks [guide] as read the first time its page is built, like a snack.
mixin _MarksRead<T extends StatefulWidget> on State<T> {
  SteadyGuide get guide;
  bool _marked = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_marked) return;
    _marked = true;
    final deps = AppScope.of(context);
    deps.reads.markRead(guide.readId, deps.clock());
  }
}

/// Library > About Steady > What Steady is: what the app does and what it
/// is not, and the way to the open-source software it is built on.
class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> with _MarksRead {
  @override
  SteadyGuide get guide => SteadyGuide.about;

  @override
  Widget build(BuildContext context) {
    final t = context.steady;
    final l = AppLocalizations.of(context);
    return ReadPage(
      topic: SteadyGuide.header,
      title: guide.title,
      body: guide.body,
      takeaway: guide.takeaway,
      sources: guide.sources,
      disclaimer: l.aboutDisclaimer,
      extra: [
        GroupedSection(
          children: [
            GroupedRow(
              key: const Key('about.methodology'),
              title: SteadyGuide.methodology.title,
              trailing: const GroupedChevron(),
              onTap: () => context.push(Routes.methodology),
            ),
            GroupedRow(
              key: const Key('about.opensource'),
              title: OpenSourceCopy.settingsRow,
              trailing: const GroupedChevron(),
              onTap: () => context.push(Routes.openSource),
            ),
          ],
        ),
        SizedBox(height: t.space.s),
      ],
    );
  }
}

/// Library > About Steady > How the numbers are worked out: the bands and
/// every number, with the limits in use (App Store guideline 1.4.1:
/// disclose the methodology).
class MethodologyScreen extends StatefulWidget {
  const MethodologyScreen({super.key});

  @override
  State<MethodologyScreen> createState() => _MethodologyScreenState();
}

class _MethodologyScreenState extends State<MethodologyScreen> with _MarksRead {
  @override
  SteadyGuide get guide => SteadyGuide.methodology;

  @override
  Widget build(BuildContext context) {
    final t = context.steady;
    final l = AppLocalizations.of(context);
    final settings = context.watch<SettingsCubit>().state;
    return ReadPage(
      topic: SteadyGuide.header,
      title: guide.title,
      body: guide.body,
      takeaway: guide.takeaway,
      sources: guide.sources,
      disclaimer: l.aboutDisclaimer,
      extra: [
        for (final m in InsightCopy(
          Formats(unit: settings.unit),
        ).methodology(range: settings.settings.targetRange)) ...[
          Text(
            m.title,
            style: t.type.headline.copyWith(color: t.colors.labelPrimary),
          ),
          SizedBox(height: t.space.xs),
          Text(
            m.body,
            style: t.type.body.copyWith(
              color: t.colors.labelSecondary,
              height: 1.5,
            ),
          ),
          SizedBox(height: t.space.l),
        ],
      ],
    );
  }
}
