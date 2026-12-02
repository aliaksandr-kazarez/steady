import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:steady_core/steady_core.dart';

import 'database.dart';

/// [LogRepository] over the `log_entries` table. One table holds meals,
/// activities and notes; `type` says which, and the columns a type does
/// not use stay null.
final class SqlLogRepository implements LogRepository {
  SqlLogRepository(this._db);

  final SteadyDatabase _db;
  final _changed = StreamController<void>.broadcast();

  static const _columns =
      'id, type, time, utc_offset, note, title, photo_path, tags, '
      'activity_kind, duration, origin';

  @override
  Future<void> save(LogEntry entry) async {
    final (type, title, photo, tags, kind, duration, origin) = switch (entry) {
      MealEntry(:final title, :final photoPath, :final tags) => (
        'meal',
        title,
        photoPath,
        jsonEncode(tags),
        null,
        null,
        null,
      ),
      ActivityEntry(:final kind, :final duration, :final origin) => (
        'activity',
        null,
        null,
        null,
        kind.name,
        duration.inMicroseconds,
        origin.name,
      ),
      NoteEntry() => ('note', null, null, null, null, null, null),
    };
    await _db.customStatement(
      'INSERT OR REPLACE INTO log_entries ($_columns) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      [
        entry.id,
        type,
        encodeTime(entry.time),
        entry.utcOffset.inMicroseconds,
        entry.note,
        title,
        photo,
        tags,
        kind,
        duration,
        origin,
      ],
    );
    _changed.add(null);
  }

  @override
  Future<void> delete(String id) async {
    await _db.customStatement('DELETE FROM log_entries WHERE id = ?', [id]);
    _changed.add(null);
  }

  @override
  Future<LogEntry?> byId(String id) async {
    final row = await _db
        .customSelect(
          'SELECT $_columns FROM log_entries WHERE id = ?',
          variables: [Variable(id)],
        )
        .getSingleOrNull();
    return row == null ? null : _decode(row);
  }

  @override
  Future<List<LogEntry>> range(DateTime from, DateTime to) async {
    final rows = await _db
        .customSelect(
          'SELECT $_columns FROM log_entries WHERE time >= ? AND time < ? '
          'ORDER BY time, id',
          variables: [
            Variable(encodeTime(from.toUtc())),
            Variable(encodeTime(to.toUtc())),
          ],
        )
        .get();
    return [for (final row in rows) _decode(row)];
  }

  @override
  Stream<List<LogEntry>> watch(DateTime from, DateTime to) =>
      Stream<List<LogEntry>>.multi((listener) {
        List<LogEntry>? last;
        var cancelled = false;
        var queue = Future<void>.value();

        // Queries run one after another, so results arrive in order.
        void refresh() {
          queue = queue.then((_) async {
            if (cancelled) return;
            final next = await range(from, to);
            if (cancelled || (last != null && _same(last!, next))) return;
            last = next;
            listener.add(next);
          });
        }

        final sub = _changed.stream.listen((_) => refresh());
        refresh();
        listener.onCancel = () {
          cancelled = true;
          return sub.cancel();
        };
      });

  /// Closes the change stream. The database is closed by its owner.
  Future<void> close() => _changed.close();

  static bool _same(List<LogEntry> a, List<LogEntry> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static LogEntry _decode(QueryRow row) {
    final id = row.read<String>('id');
    final time = decodeTime(row.read<int>('time'));
    final offset = Duration(microseconds: row.read<int>('utc_offset'));
    final note = row.readNullable<String>('note');
    return switch (row.read<String>('type')) {
      'meal' => MealEntry(
        id: id,
        time: time,
        utcOffset: offset,
        note: note,
        title: row.read<String>('title'),
        photoPath: row.readNullable<String>('photo_path'),
        tags: [
          for (final t in jsonDecode(
            row.readNullable<String>('tags') ?? '[]',
          ) as List<Object?>)
            t as String,
        ],
      ),
      'activity' => ActivityEntry(
        id: id,
        time: time,
        utcOffset: offset,
        note: note,
        kind: ActivityKind.values.byName(row.read<String>('activity_kind')),
        duration: Duration(microseconds: row.read<int>('duration')),
        origin: EntryOrigin.values.byName(row.read<String>('origin')),
      ),
      'note' => NoteEntry(id: id, time: time, utcOffset: offset, note: note!),
      final other => throw StateError('Unknown log entry type $other'),
    };
  }
}
