import '../model/workout.dart';

/// A place finished workouts come from, such as Apple Health or Health
/// Connect. Every method throws `SourceException` on failure.
abstract interface class WorkoutSource {
  /// The store's product name, for settings texts ("Apple Health").
  String get name;

  /// Shows the system sheet that asks to read workouts. False when the
  /// person declined or the sheet could not be shown. Apple Health answers
  /// true even when reading was declined; reads then come back empty.
  Future<bool> requestAccess();

  /// Workouts that start in `from <= start < to`, in any order.
  Future<List<ImportedWorkout>> workouts(DateTime from, DateTime to);
}
