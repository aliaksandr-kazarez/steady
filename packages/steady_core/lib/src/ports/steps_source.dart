import '../model/activity_sample.dart';

/// A place step counts come from, such as Apple Health or Health Connect.
/// Every method throws `SourceException` on failure.
abstract interface class StepsSource {
  /// The store's product name, for settings texts ("Apple Health").
  String get name;

  /// Shows the system sheet that asks to read steps. False when the person
  /// declined or the sheet could not be shown. Apple Health answers true
  /// even when reading was declined; reads then come back empty.
  Future<bool> requestAccess();

  /// Hourly step totals ([ActivitySampleKind.steps], value in steps) for
  /// the hours from [from], which is on the hour, up to [to]. Hours
  /// without steps are left out. The last hour may still be running.
  Future<List<ActivitySample>> steps(DateTime from, DateTime to);
}
