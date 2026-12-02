import 'dart:async';

import '../model/time_range.dart';
import '../ports/repositories.dart';

/// Recomputes the derived values affected by [changed], for example the
/// day summaries of the days it touches.
typedef DerivedRecompute = Future<void> Function(
  TimeRange changed,
  DerivedCache cache,
);

/// Keeps the [DerivedCache] in step with the stored data.
///
/// It listens to the glucose and activity repositories. For every changed
/// range it drops the cached values whose `covers` overlaps it, then runs
/// each [recompute] for that range only. Changes that arrive while a
/// recompute runs are merged into one follow-up pass.
///
/// Log entries have no change stream; code that saves or deletes an entry
/// calls [invalidate] with the span the entry affects.
final class DerivedUpdater {
  DerivedUpdater({
    required this.cache,
    required this.glucose,
    this.activity,
    this.recompute = const [],
  });

  final DerivedCache cache;
  final GlucoseRepository glucose;
  final ActivityRepository? activity;
  final List<DerivedRecompute> recompute;

  final _subs = <StreamSubscription<TimeRange>>[];
  final _updated = StreamController<TimeRange>.broadcast();
  TimeRange? _pending;
  Future<void>? _running;

  /// Each range after its values were dropped and recomputed.
  Stream<TimeRange> get updated => _updated.stream;

  void start() {
    if (_subs.isNotEmpty) return;
    _subs.add(glucose.changes.listen(_enqueue));
    final a = activity;
    if (a != null) _subs.add(a.changes.listen(_enqueue));
  }

  /// Drops and recomputes the values that overlap [range].
  Future<void> invalidate(TimeRange range) {
    _enqueue(range);
    return idle;
  }

  /// Completes when no update is pending.
  Future<void> get idle async {
    while (_running != null) {
      await _running;
    }
  }

  void _enqueue(TimeRange range) {
    final p = _pending;
    _pending = p == null ? range : p.union(range);
    _running ??= _drain().whenComplete(() => _running = null);
  }

  Future<void> _drain() async {
    while (_pending != null) {
      final range = _pending!;
      _pending = null;
      await cache.invalidate(range);
      for (final r in recompute) {
        await r(range, cache);
      }
      if (!_updated.isClosed) _updated.add(range);
    }
  }

  Future<void> stop() async {
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
    await idle;
    await _updated.close();
  }
}
