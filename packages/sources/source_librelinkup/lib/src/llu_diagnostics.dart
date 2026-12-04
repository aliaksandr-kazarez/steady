import 'package:meta/meta.dart';
import 'package:steady_core/steady_core.dart';

/// What the diagnostics log shows about LibreLinkUp. It has no email,
/// password, token, name or patient id by construction.
@immutable
final class LluDiagnostics {
  const LluDiagnostics({
    required this.status,
    this.region,
    this.lastFetchAt,
    this.graphPoints,
    this.newestReading,
    this.lastError,
  });

  final SourceStatus status;

  /// The LibreLinkUp region the account lives in; null for global.
  final String? region;
  final DateTime? lastFetchAt;

  /// How many history points the last graph had.
  final int? graphPoints;

  /// Time of the newest value seen.
  final DateTime? newestReading;
  final String? lastError;

  LluDiagnostics copyWith({
    SourceStatus? status,
    String? Function()? region,
    DateTime? Function()? lastFetchAt,
    int? Function()? graphPoints,
    DateTime? Function()? newestReading,
    String? Function()? lastError,
  }) => LluDiagnostics(
    status: status ?? this.status,
    region: region != null ? region() : this.region,
    lastFetchAt: lastFetchAt != null ? lastFetchAt() : this.lastFetchAt,
    graphPoints: graphPoints != null ? graphPoints() : this.graphPoints,
    newestReading: newestReading != null ? newestReading() : this.newestReading,
    lastError: lastError != null ? lastError() : this.lastError,
  );

  /// For the diagnostics log, which can be shared: never a reading's value
  /// or time.
  Map<String, Object?> toJson() => {
    'status': status.state.name,
    if (status.error != null) 'error': status.error!.name,
    'region': region ?? 'global',
    if (lastFetchAt != null) 'lastFetchAt': lastFetchAt!.toIso8601String(),
    if (graphPoints != null) 'graphPoints': graphPoints,
    'hasReadings': newestReading != null,
    if (lastError != null) 'lastError': lastError,
  };

  @override
  bool operator ==(Object other) =>
      other is LluDiagnostics &&
      other.status == status &&
      other.region == region &&
      other.lastFetchAt == lastFetchAt &&
      other.graphPoints == graphPoints &&
      other.newestReading == newestReading &&
      other.lastError == lastError;

  @override
  int get hashCode => Object.hash(
    status,
    region,
    lastFetchAt,
    graphPoints,
    newestReading,
    lastError,
  );
}
