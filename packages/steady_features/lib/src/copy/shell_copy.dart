import 'package:steady_core/steady_core.dart';

/// Wording the shell's Cubits produce. Plain, calm and descriptive: the app
/// reports what a source is doing, never what the person should do about
/// their glucose.
abstract final class ShellCopy {
  static String sourceState(SourceStatus status) => switch (status.state) {
    SourceState.needsSetup => 'Not connected',
    SourceState.connecting => 'Connecting',
    SourceState.connected => 'Connected',
    SourceState.stale => 'Connected, no new readings',
    SourceState.error => sourceError(status.error ?? SourceErrorKind.unknown),
  };

  static String sourceError(SourceErrorKind kind) => switch (kind) {
    SourceErrorKind.permissionDenied => 'Permission not granted',
    SourceErrorKind.authFailed => 'Sign-in not accepted',
    SourceErrorKind.network => 'No connection',
    SourceErrorKind.rateLimited => 'Paused by the service, retrying later',
    SourceErrorKind.bluetoothOff => 'Bluetooth is off',
    SourceErrorKind.sensorNotFound => 'Sensor not found',
    SourceErrorKind.sensorEnded => 'Sensor has ended',
    SourceErrorKind.unavailable => 'Not available on this device',
    SourceErrorKind.unknown => 'Something went wrong',
  };

  /// "70–180 mg/dL" or "3.9–10.0 mmol/L".
  static String range(TargetRange range, GlucoseUnit unit) =>
      '${unit.format(range.low)}–${unit.format(range.high)} ${unit.label}';

  static String unitName(GlucoseUnit unit) => unit.label;
}

/// `HH:mm` in the device's local time.
String formatClock(DateTime t) {
  final l = t.toLocal();
  return '${_two(l.hour)}:${_two(l.minute)}';
}

/// `yyyy-MM-dd HH:mm:ss` in the device's local time.
String formatTimestamp(DateTime t) {
  final l = t.toLocal();
  return '${l.year}-${_two(l.month)}-${_two(l.day)} '
      '${_two(l.hour)}:${_two(l.minute)}:${_two(l.second)}';
}

/// "just now", "4 min ago", "3 h ago", "2 d ago".
String formatAgo(DateTime then, DateTime now) {
  final d = now.difference(then);
  if (d.inMinutes < 1) return 'just now';
  if (d.inHours < 1) return '${d.inMinutes} min ago';
  if (d.inDays < 1) return '${d.inHours} h ago';
  return '${d.inDays} d ago';
}

String _two(int v) => v.toString().padLeft(2, '0');
