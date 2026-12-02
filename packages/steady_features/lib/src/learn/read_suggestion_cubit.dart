import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:meta/meta.dart';
import 'package:steady_core/steady_core.dart';

import 'learn_cubit.dart';
import 'read_triggers.dart';
import 'snack_picker.dart';

/// A read offered in one place of the app.
@immutable
final class ReadSuggestion {
  const ReadSuggestion({
    required this.snack,
    required this.reason,
    required this.read,
  });

  static const plainReason = 'A short read';

  final Snack snack;

  /// What it is about, or why it is shown now: its topic ("Food"), or
  /// "For your first days".
  final String reason;

  /// True once it has been opened (today; older ones are not offered).
  final bool read;

  @override
  bool operator ==(Object other) =>
      other is ReadSuggestion &&
      other.snack == snack &&
      other.reason == reason &&
      other.read == read;

  @override
  int get hashCode => Object.hash(snack, reason, read);
}

/// Picks the read for one place from what the data shows there
/// ([setTriggers]) and what has been opened already. Null when there is
/// nothing to offer.
final class ReadSuggestionCubit extends Cubit<ReadSuggestion?> {
  ReadSuggestionCubit({
    required this.content,
    required this.reads,
    required this.clock,
    List<String> triggers = const [],
    this.fallback = true,
    // ignore: prefer_initializing_formals, the field is private and changes
  }) : _triggers = triggers,
       super(null) {
    _sub = reads.watch().listen((r) {
      _readAt = r;
      _pick();
    });
    unawaited(_loadContent());
  }

  final ContentRepository content;
  final ReadProgressStore reads;
  final Clock clock;

  /// Whether to offer the next unread read when no trigger has one.
  final bool fallback;

  late final StreamSubscription<Map<String, DateTime>> _sub;
  List<String> _triggers;
  List<Snack>? _snacks;
  Map<String, DateTime>? _readAt;

  Future<void> _loadContent() async {
    try {
      _snacks = await content.all();
    } on Object {
      _snacks = const [];
    }
    _pick();
  }

  /// What the data shows now, most pressing first.
  void setTriggers(List<String> triggers) {
    if (_same(triggers, _triggers)) return;
    _triggers = triggers;
    _pick();
  }

  void _pick() {
    final snacks = _snacks, readAt = _readAt;
    if (isClosed || snacks == null || readAt == null) return;
    final pick = SnackPicker.forMoment(
      snacks,
      _triggers,
      clock(),
      readAt: readAt,
      fallback: fallback,
    );
    emit(
      pick == null
          ? null
          : ReadSuggestion(
              snack: pick.snack,
              reason:
                  ReadTrigger.reason(pick.trigger) ??
                  (pick.snack.topics.isEmpty
                      ? ReadSuggestion.plainReason
                      : snackTopicName(pick.snack.topics.first)),
              read: readAt.containsKey(pick.snack.id),
            ),
    );
  }

  static bool _same(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  Future<void> close() async {
    await _sub.cancel();
    return super.close();
  }
}
