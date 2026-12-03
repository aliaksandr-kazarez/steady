import 'package:flutter/services.dart';

/// `steady/background`: how the phone's background wake-ups reach Dart
/// (`BackgroundWake` in ios/Runner/AppDelegate.swift).
///
/// The native side calls `refresh` on the app's engine when HealthKit has
/// new glucose or iOS runs a background app refresh; a short-lived background engine calls `done` back when it
/// has finished.
const backgroundChannel = MethodChannel('steady/background');

/// Answers `refresh` by running [refresh] and replying when it is done.
void answerBackgroundRefresh(Future<void> Function() refresh) {
  backgroundChannel.setMethodCallHandler((call) async {
    if (call.method != 'refresh') {
      throw MissingPluginException('No ${call.method} on steady/background');
    }
    await refresh();
    return null;
  });
}

/// Tells the native side the background engine's work is done.
Future<void> reportBackgroundDone() async {
  try {
    await backgroundChannel.invokeMethod<void>('done');
  } on MissingPluginException {
    // No native side (tests).
  }
}
