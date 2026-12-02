import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:steady_core/steady_core.dart' show Snack;
import 'package:steady_features/steady_features.dart';
import 'package:steady_ui/steady_ui.dart';

import '../../app/dependencies.dart';
import '../../app/routes.dart';
import '../../l10n/gen/app_localizations.dart';
import '../shell/page.dart';

/// One read: title, body, the takeaway and where it is based on. Opening
/// it marks it as read.
class SnackScreen extends StatefulWidget {
  const SnackScreen({super.key, required this.snackId});

  final String snackId;

  @override
  State<SnackScreen> createState() => _SnackScreenState();
}

class _SnackScreenState extends State<SnackScreen> {
  Future<Snack?>? _snack;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_snack != null) return;
    final deps = AppScope.of(context);
    _snack = deps.content.byId(widget.snackId).then((snack) async {
      if (snack != null) await deps.reads.markRead(snack.id, deps.clock());
      return snack;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return FutureBuilder<Snack?>(
      future: _snack,
      builder: (context, snapshot) {
        final snack = snapshot.data;
        if (snack == null) {
          return SteadyPage(
            title: l.libraryTitle,
            children: [
              if (snapshot.connectionState == ConnectionState.done)
                EmptyState(
                  key: const Key('snack.missing'),
                  title: l.learnEmpty,
                  message: l.learnEmptyBody,
                )
              else
                const LoadingState(),
            ],
          );
        }
        return _SnackView(snack: snack);
      },
    );
  }
}

class _SnackView extends StatelessWidget {
  const _SnackView({required this.snack});

  final Snack snack;

  @override
  Widget build(BuildContext context) => ReadPage(
    topic: snackTopicName(snack.topics.first),
    title: snack.title,
    body: snack.body,
    takeaway: snack.takeaway,
    sources: [for (final s in snack.sources) (label: s.label, url: s.url)],
  );
}

/// The layout of every read in the Library: topic, title, short
/// paragraphs, anything the page adds ([extra]), the takeaway, what it is
/// based on, and the way back to every read.
class ReadPage extends StatelessWidget {
  const ReadPage({
    super.key,
    required this.topic,
    required this.title,
    required this.body,
    required this.takeaway,
    required this.sources,
    this.extra = const [],
    this.disclaimer,
  });

  final String topic;
  final String title;

  /// Paragraphs split by a blank line.
  final String body;
  final String takeaway;
  final List<SourceLinkLine> sources;
  final List<Widget> extra;

  /// Replaces the Library's general disclaimer.
  final String? disclaimer;

  @override
  Widget build(BuildContext context) {
    final t = context.steady;
    final l = AppLocalizations.of(context);
    return SteadyPage(
      title: title,
      children: [
        Text(
          topic.toUpperCase(),
          style: t.type.caption.copyWith(color: t.colors.labelTertiary),
        ),
        SizedBox(height: t.space.m),
        for (final paragraph in body.split('\n\n'))
          Padding(
            padding: EdgeInsets.only(bottom: t.space.l),
            child: Text(
              paragraph,
              key: const Key('snack.paragraph'),
              style: t.type.body.copyWith(
                color: t.colors.labelPrimary,
                height: 1.5,
              ),
            ),
          ),
        ...extra,
        if (takeaway.isNotEmpty) ...[
          SectionHeader(l.snackTakeaway),
          Text(
            takeaway,
            key: const Key('snack.takeaway'),
            style: t.type.headline.copyWith(color: t.colors.labelPrimary),
          ),
        ],
        if (sources.isNotEmpty) SectionHeader(l.snackBasedOn),
        for (final s in sources)
          Pressable(
            key: Key('snack.link.${s.url}'),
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
                    key: const Key('snack.source'),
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
        SizedBox(height: t.space.xl),
        // The way on: every read, with how many have been opened.
        BlocBuilder<LibraryCubit, LibraryState>(
          builder: (context, library) => Panel(
            children: [
              LinkRow(
                key: const Key('snack.library'),
                framed: false,
                title: l.snackAllReads,
                subtitle: library.loaded && !library.failed && library.total > 0
                    ? library.progressText
                    : null,
                onTap: () => context.go(Routes.library),
              ),
            ],
          ),
        ),
        SizedBox(height: t.space.l),
        Disclaimer(disclaimer ?? l.learnDisclaimer),
      ],
    );
  }
}
