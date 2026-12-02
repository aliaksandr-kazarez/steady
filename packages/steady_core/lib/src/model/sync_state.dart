import 'package:meta/meta.dart';

import 'source_id.dart';

/// Where the sync of one source stands. Shown on the diagnostics screen.
@immutable
final class SyncState {
  SyncState({
    required this.source,
    DateTime? cursor,
    DateTime? lastSuccess,
    this.lastError,
  }) : cursor = cursor?.toUtc(),
       lastSuccess = lastSuccess?.toUtc();

  final SourceId source;

  /// Time of the newest reading fetched so far; the next fetch starts a
  /// little before it.
  final DateTime? cursor;
  final DateTime? lastSuccess;
  final String? lastError;

  @override
  bool operator ==(Object other) =>
      other is SyncState &&
      other.source == source &&
      other.cursor == cursor &&
      other.lastSuccess == lastSuccess &&
      other.lastError == lastError;

  @override
  int get hashCode => Object.hash(source, cursor, lastSuccess, lastError);
}
