import 'dart:async';

import 'package:steady_core/steady_core.dart';

import '../sources/sources_cubit.dart';
import 'glance_composer.dart';

/// Keeps the Home Screen and Lock Screen widgets up to date: whenever the
/// stored readings or the settings (unit, target range) change, it composes
/// a new [GlanceSnapshot] and hands it to the [publisher].
///
/// A snapshot that would show the same as the last one is not sent again,
/// so widgets are only reloaded when something changed. Overlapping
/// triggers are merged into one follow-up.
final class GlanceFeed {
  GlanceFeed({
    required this.readings,
    required this.settings,
    required this.publisher,
    required this.clock,
    this.composer = const GlanceComposer(),
    this.log,
  });

  final GlucoseRepository readings;
  final SettingsStore settings;
  final GlancePublisher publisher;
  final Clock clock;
  final GlanceComposer composer;
  final DiagnosticsSink? log;

  final _subs = <StreamSubscription<Object?>>[];
  AppSettings? _settings;
  GlanceSnapshot? _last;
  Future<void>? _running;
  bool _again = false;

  /// The last snapshot handed to the publisher.
  GlanceSnapshot? get last => _last;

  /// Completes when the work triggered so far is done. For tests.
  Future<void> get idle async {
    while (_running != null) {
      await _running;
    }
  }

  void start() {
    if (_subs.isNotEmpty) return;
    _subs
      ..add(
        settings.watch().listen((s) {
          _settings = s;
          unawaited(update());
        }),
      )
      ..add(readings.changes.listen((_) => unawaited(update())));
  }

  /// Composes now and publishes when the result differs from the last one.
  Future<void> update() {
    final running = _running;
    if (running != null) {
      _again = true;
      return running;
    }
    final done = _publish().whenComplete(() => _running = null);
    _running = done;
    return done;
  }

  Future<void> _publish() async {
    do {
      _again = false;
      try {
        final s = _settings ??= await settings.read();
        final snapshot = await composer.load(readings, s, clock());
        final last = _last;
        if (last != null && last.sameContentAs(snapshot)) continue;
        await publisher.publish(snapshot);
        _last = snapshot;
      } on Object catch (e) {
        log?.add('widgets', 'could not update: $e');
      }
    } while (_again);
  }

  Future<void> stop() async {
    final subs = List.of(_subs);
    _subs.clear();
    await Future.wait(subs.map((s) => s.cancel()));
    await idle;
  }
}
