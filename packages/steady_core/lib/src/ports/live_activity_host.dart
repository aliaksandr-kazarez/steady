import '../model/glance_snapshot.dart';

/// Whether this phone can show the live glucose view on the Lock Screen
/// and in the Dynamic Island.
enum LiveActivitySupport {
  /// Not on this phone or system (Android, older iOS, tests).
  unsupported,

  /// The system supports it, but Live Activities are turned off for
  /// Steady in the system settings.
  turnedOffInSystem,

  available,
}

/// The live glucose view on the Lock Screen and in the Dynamic Island
/// (an iOS Live Activity).
///
/// Starting it is only allowed while the app is in front, so [show] is
/// only called then. Later snapshots reach a running view through the
/// widgets' [GlancePublisher], in front or in the background.
abstract interface class LiveActivityHost {
  Future<LiveActivitySupport> support();

  /// Shows [snapshot], starting the view if none is running (for example
  /// after the system ended it, eight hours after it started). Answers
  /// what it did, in a few words for the diagnostics log, or null.
  Future<String?> show(GlanceSnapshot snapshot);

  /// Ends the view and takes it off the Lock Screen.
  Future<void> end();
}

/// Where there is no live view.
final class NoLiveActivityHost implements LiveActivityHost {
  const NoLiveActivityHost();

  @override
  Future<LiveActivitySupport> support() async =>
      LiveActivitySupport.unsupported;

  @override
  Future<String?> show(GlanceSnapshot snapshot) async => null;

  @override
  Future<void> end() async {}
}
