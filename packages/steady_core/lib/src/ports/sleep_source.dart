import '../model/activity_sample.dart';

/// A place time asleep comes from, such as Apple Health or Health
/// Connect. Every method throws `SourceException` on failure.
abstract interface class SleepSource {
  /// The store's product name, for settings texts ("Apple Health").
  String get name;

  /// Shows the system sheet that asks to read sleep. False when the person
  /// declined or the sheet could not be shown. Apple Health answers true
  /// even when reading was declined; reads then come back empty.
  Future<bool> requestAccess();

  /// Sleep blocks ([ActivitySampleKind.sleep], value in minutes asleep)
  /// that start in `from <= start < to`, in any order.
  Future<List<ActivitySample>> sleep(DateTime from, DateTime to);
}
