import 'dart:async';

import 'package:meta/meta.dart';

import '../clock.dart';
import '../model/glance_snapshot.dart';
import '../model/glucose_reading.dart';
import '../model/sync_state.dart';
import '../model/time_range.dart';
import '../ports/glance_publisher.dart';
import '../ports/glucose_source.dart';
import '../ports/repositories.dart';

/// What one [GlucoseSync.syncNow] did.
@immutable
final class SyncResult {
  const SyncResult({required this.window, required this.fetched, this.error});

  /// The span that was asked of the source.
  final TimeRange window;

  /// How many readings the source returned (changed or not).
  final int fetched;

  /// Set when the source failed; the error is also in the sync state.
  final Object? error;

  bool get ok => error == null;
}

/// Keeps the [GlucoseRepository] up to date from one [GlucoseSource].
///
/// It owns the sync cursor in the [SyncStateStore]. Every [syncNow] fetches
/// from the cursor minus [overlap] up to now, so readings a source fills in
/// late are picked up, and storing the same readings again changes
/// nothing. The first sync reaches back [firstSyncLookback] (or as far as
/// the source can). Long windows are fetched in [chunk]-sized pieces, and
/// the cursor is saved after each one, so an interrupted first sync
/// resumes where it stopped.
///
/// [start] also stores every live batch the source delivers, and, with an
/// interval, runs [syncNow] on a timer. The app calls [syncNow] on resume.
///
/// When a [glance] publisher is given, a new [GlanceSnapshot] is built by
/// [composeGlance] and published after every change to the stored
/// readings.
final class GlucoseSync {
  GlucoseSync({
    required this.source,
    required this.repository,
    required this.state,
    required this.clock,
    this.overlap = const Duration(hours: 2),
    this.firstSyncLookback = const Duration(days: 14),
    this.chunk = const Duration(days: 2),
    this.glance,
    this.composeGlance,
  }) : assert(
         glance == null || composeGlance != null,
         'A glance publisher needs composeGlance',
       );

  final GlucoseSource source;
  final GlucoseRepository repository;
  final SyncStateStore state;
  final Clock clock;
  final Duration overlap;
  final Duration firstSyncLookback;
  final Duration chunk;
  final GlancePublisher? glance;

  /// Builds the snapshot for [glance] from the stored readings.
  final Future<GlanceSnapshot> Function(GlucoseRepository repository)?
  composeGlance;

  /// A fetch may look this far past now, for sources whose clock runs a
  /// little ahead of the phone's.
  static const clockSkew = Duration(minutes: 5);

  Future<SyncResult>? _running;
  StreamSubscription<List<GlucoseReading>>? _live;
  StreamSubscription<TimeRange>? _changes;
  Timer? _timer;
  var _liveQueue = Future<void>.value();

  /// Fetches what is new since the cursor and stores it. Calls made while a
  /// sync is running share its result. Source failures do not throw: they
  /// are recorded in the sync state and returned in [SyncResult.error].
  Future<SyncResult> syncNow() =>
      _running ??= _sync().whenComplete(() => _running = null);

  Future<SyncResult> _sync() async {
    final now = clock().toUtc();
    final before = await state.read(source.id);
    var cursor = before?.cursor;

    var from = cursor != null
        ? cursor.subtract(overlap)
        : now.subtract(firstSyncLookback);
    final depth = source.capabilities.historyDepth;
    if (depth != null && from.isBefore(now.subtract(depth))) {
      from = now.subtract(depth);
    }
    final to = now.add(clockSkew);
    if (!from.isBefore(to)) from = to.subtract(overlap);
    final window = TimeRange(from, to);

    var fetched = 0;
    try {
      var start = from;
      while (start.isBefore(to)) {
        final next = start.add(chunk);
        final end = next.isBefore(to) ? next : to;
        final readings = await source.fetch(start, end);
        fetched += readings.length;
        await repository.upsert(readings);
        cursor = _newest(cursor, readings);
        if (end != to) {
          await state.write(
            SyncState(
              source: source.id,
              cursor: cursor,
              lastSuccess: before?.lastSuccess,
              lastError: before?.lastError,
            ),
          );
        }
        start = end;
      }
      await state.write(
        SyncState(source: source.id, cursor: cursor, lastSuccess: now),
      );
      return SyncResult(window: window, fetched: fetched);
    } on Exception catch (e) {
      await state.write(
        SyncState(
          source: source.id,
          cursor: cursor,
          lastSuccess: before?.lastSuccess,
          lastError: e.toString(),
        ),
      );
      return SyncResult(window: window, fetched: fetched, error: e);
    }
  }

  static DateTime? _newest(DateTime? cursor, List<GlucoseReading> readings) {
    for (final r in readings) {
      if (cursor == null || r.time.isAfter(cursor)) cursor = r.time;
    }
    return cursor;
  }

  /// Starts following the source: stores live batches, publishes glances,
  /// runs a first [syncNow] and then one every [every] if given. Returns
  /// the first sync's result.
  Future<SyncResult> start({Duration? every}) {
    _live ??= source.watch().listen(_onLive);
    if (glance != null) {
      _changes ??= repository.changes.listen((_) => unawaited(publishGlance()));
    }
    if (every != null) {
      _timer?.cancel();
      _timer = Timer.periodic(every, (_) => unawaited(syncNow()));
    }
    return syncNow();
  }

  void _onLive(List<GlucoseReading> batch) {
    if (batch.isEmpty) return;
    _liveQueue = _liveQueue.then((_) async {
      await repository.upsert(batch);
      final before = await state.read(source.id);
      final cursor = _newest(before?.cursor, batch);
      if (cursor != before?.cursor) {
        await state.write(
          SyncState(
            source: source.id,
            cursor: cursor,
            lastSuccess: clock(),
            lastError: before?.lastError,
          ),
        );
      }
    });
  }

  /// Builds and publishes a glance now. Does nothing without [glance].
  Future<void> publishGlance() async {
    final publisher = glance, compose = composeGlance;
    if (publisher == null || compose == null) return;
    await publisher.publish(await compose(repository));
  }

  /// Waits until every live batch received so far is stored.
  Future<void> get idle async {
    await _liveQueue;
    await _running;
  }

  /// Stops the timer and the live subscription. A running sync finishes.
  Future<void> stop() async {
    _timer?.cancel();
    _timer = null;
    await _live?.cancel();
    _live = null;
    await _changes?.cancel();
    _changes = null;
    await idle;
  }
}
