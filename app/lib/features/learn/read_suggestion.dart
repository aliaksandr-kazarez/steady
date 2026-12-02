import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:steady_features/steady_features.dart';
import 'package:steady_ui/steady_ui.dart';

import '../../app/dependencies.dart';
import '../../app/routes.dart';
import '../../l10n/gen/app_localizations.dart';

/// One short read, offered where it fits what the screen shows.
///
/// [triggers] say what the data shows here, most pressing first (see
/// `ReadTrigger`). Takes no space when there is nothing to offer. [place]
/// names it for tests: its key is `read.<place>`.
class ReadSuggestionRow extends StatefulWidget {
  const ReadSuggestionRow({
    super.key,
    required this.place,
    required this.triggers,
    this.fallback = true,
    this.padding = EdgeInsets.zero,
  });

  final String place;
  final List<String> triggers;

  /// Whether to offer the next unread read when no trigger has one.
  final bool fallback;

  /// Space around the row, only taken when a read is shown.
  final EdgeInsets padding;

  @override
  State<ReadSuggestionRow> createState() => _ReadSuggestionRowState();
}

class _ReadSuggestionRowState extends State<ReadSuggestionRow> {
  ReadSuggestionCubit? _cubit;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_cubit != null) return;
    final deps = AppScope.of(context);
    _cubit = ReadSuggestionCubit(
      content: deps.content,
      reads: deps.reads,
      clock: deps.clock,
      triggers: widget.triggers,
      fallback: widget.fallback,
    );
  }

  @override
  void didUpdateWidget(ReadSuggestionRow old) {
    super.didUpdateWidget(old);
    _cubit?.setTriggers(widget.triggers);
  }

  @override
  void dispose() {
    _cubit?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return BlocBuilder<ReadSuggestionCubit, ReadSuggestion?>(
      bloc: _cubit,
      builder: (context, s) {
        if (s == null) return const SizedBox.shrink();
        return Padding(
          padding: widget.padding,
          child: Panel(
            children: [
              ReadRow(
                framed: false,
                key: Key('read.${widget.place}'),
                reason: s.reason,
                title: s.snack.title,
                body: s.snack.takeaway.isEmpty
                    ? s.snack.body.split('\n\n').first
                    : s.snack.takeaway,
                read: s.read,
                readLabel: l.libraryRead,
                onTap: () => context.push(Routes.snack(s.snack.id)),
              ),
            ],
          ),
        );
      },
    );
  }
}
