import 'package:meta/meta.dart';
import 'package:steady_core/steady_core.dart';

import 'glucose_mapping.dart';
import 'health_gateway.dart';

/// What the Health source knows about itself, for the diagnostics screen
/// and its copyable log. Technical facts only, never advice.
@immutable
final class HealthDiagnostics {
  const HealthDiagnostics({
    required this.platform,
    required this.status,
    this.availability,
    this.access,
    this.lastFetchAt,
    this.lastWindow,
    this.lastReport,
    this.newestReading,
    this.lastError,
  });

  final HealthPlatform platform;
  final SourceStatus status;

  /// The last availability check, or null before the first.
  final HealthAvailability? availability;

  /// The last read-access answer: true, false, or null where the store
  /// does not tell (iOS).
  final bool? access;
  final DateTime? lastFetchAt;
  final TimeRange? lastWindow;
  final GlucoseMappingReport? lastReport;

  /// The newest reading seen in any fetch since the app started.
  final GlucoseReading? newestReading;
  final String? lastError;

  HealthDiagnostics copyWith({
    SourceStatus? status,
    HealthAvailability? availability,
    bool? Function()? access,
    DateTime? lastFetchAt,
    TimeRange? lastWindow,
    GlucoseMappingReport? lastReport,
    GlucoseReading? newestReading,
    String? Function()? lastError,
  }) => HealthDiagnostics(
    platform: platform,
    status: status ?? this.status,
    availability: availability ?? this.availability,
    access: access != null ? access() : this.access,
    lastFetchAt: lastFetchAt ?? this.lastFetchAt,
    lastWindow: lastWindow ?? this.lastWindow,
    lastReport: lastReport ?? this.lastReport,
    newestReading: newestReading ?? this.newestReading,
    lastError: lastError != null ? lastError() : this.lastError,
  );

  /// A flat map for the diagnostics log: states, times of fetches and
  /// counts only. Never a reading's value or time, and never the names of
  /// the apps that wrote them: the log can be shared.
  Map<String, Object?> toJson() => {
    'platform': platform.label,
    'status': status.state.name,
    'statusError': status.error?.name,
    'statusDetail': status.detail,
    'availability': availability?.name,
    'access': access == null ? 'unknown' : (access! ? 'granted' : 'denied'),
    'lastFetchAt': lastFetchAt?.toIso8601String(),
    'lastWindow': lastWindow == null
        ? null
        : '${lastWindow!.start.toIso8601String()} '
              '${lastWindow!.end.toIso8601String()}',
    'lastReport': lastReport == null
        ? null
        : {...lastReport!.toJson(), 'writers': lastReport!.writers.length},
    'hasReadings': newestReading != null,
    'lastError': lastError,
  };
}
