import 'dart:async';

import 'package:steady_core/steady_core.dart';

import 'source_catalog.dart';
import 'sources_cubit.dart';

/// Runs a [GlucoseSync] for whichever source is active. Switching sources
/// stops the old sync and starts one for the new source; a source that
/// becomes connected (after setup or a permission grant) syncs at once.
final class ActiveSourceSync {
  ActiveSourceSync({
    required this.catalog,
    required this.settings,
    required this.readings,
    required this.syncState,
    required this.clock,
    this.log,
    this.every = const Duration(minutes: 5),
  });

  final SourceCatalog catalog;
  final SettingsStore settings;
  final GlucoseRepository readings;
  final SyncStateStore syncState;
  final Clock clock;
  final DiagnosticsSink? log;

  /// How often to sync while running, or null for only on demand.
  final Duration? every;

  StreamSubscription<AppSettings>? _settingsSub;
  StreamSubscription<SourceStatus>? _statusSub;
  GlucoseSync? _sync;
  SourceId? _current;
  bool _started = false;
  Future<void> _pending = Future.value();

  /// Completes when the work triggered so far is done. For tests.
  Future<void> get idle async {
    await _pending;
    await _sync?.idle;
  }

  void start() {
    _settingsSub ??= settings.watch().listen((s) => _follow(s.activeSource));
  }

  void _follow(SourceId? id) {
    if (id == _current) return;
    _current = id;
    final old = _sync;
    final oldStatus = _statusSub;
    _sync = null;
    _statusSub = null;
    _started = false;
    _pending = _pending.then((_) async {
      await oldStatus?.cancel();
      await old?.stop();
    });
    final source = catalog.byId(id)?.source;
    if (source == null) return;
    final sync = _sync = GlucoseSync(
      source: source,
      repository: readings,
      state: syncState,
      clock: clock,
    );
    _statusSub = source.status.listen((s) {
      if (s.state != SourceState.connected || _sync != sync) return;
      _pending = _pending.then((_) async {
        if (_sync != sync) return;
        final result = _started
            ? await sync.syncNow()
            : await sync.start(every: every);
        _started = true;
        _report(source.id, result);
      });
    });
  }

  void _report(SourceId id, SyncResult r) {
    log?.add(
      'sync',
      r.ok
          ? '$id: fetched ${r.fetched} readings'
          : '$id: fetched ${r.fetched}, ${r.error}',
    );
  }

  /// Syncs the active source now, e.g. on app resume.
  Future<void> refresh() {
    final sync = _sync, id = _current;
    if (sync == null || id == null || !_started) return Future.value();
    return _pending = _pending.then((_) async {
      _report(id, await sync.syncNow());
    });
  }

  Future<void> stop() async {
    final pending = [_settingsSub?.cancel(), _statusSub?.cancel()];
    _settingsSub = null;
    _statusSub = null;
    final sync = _sync;
    _sync = null;
    _current = null;
    await Future.wait(pending.nonNulls);
    await sync?.stop();
  }
}
