import '../model/activity_sample.dart';
import '../model/source_id.dart';

/// A place steps, workouts and sleep come from.
abstract interface class ActivitySource {
  SourceId get id;

  /// Samples that start in `from <= start < to`, oldest first.
  Future<List<ActivitySample>> fetch(DateTime from, DateTime to);
}
