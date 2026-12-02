import '../model/glance_snapshot.dart';

/// Sends the latest snapshot to the watch app and home-screen widgets.
abstract interface class GlancePublisher {
  Future<void> publish(GlanceSnapshot snapshot);
}

/// Used until the watch and widgets exist.
final class NoopGlancePublisher implements GlancePublisher {
  const NoopGlancePublisher();

  @override
  Future<void> publish(GlanceSnapshot snapshot) async {}
}
