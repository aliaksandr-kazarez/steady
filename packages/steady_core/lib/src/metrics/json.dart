import '../model/time_range.dart';

// Helpers for the JSON encodings of derived values (see `DerivedCache`).
// Times are epoch milliseconds, durations milliseconds.

Map<String, Object?> rangeToJson(TimeRange r) => {
  'start': r.start.millisecondsSinceEpoch,
  'end': r.end.millisecondsSinceEpoch,
};

TimeRange rangeFromJson(Object? json) {
  final m = json! as Map<String, Object?>;
  return TimeRange(timeFromJson(m['start']), timeFromJson(m['end']));
}

DateTime timeFromJson(Object? ms) =>
    DateTime.fromMillisecondsSinceEpoch(ms! as int, isUtc: true);

double? doubleFromJson(Object? v) => (v as num?)?.toDouble();

bool listEquals<T>(List<T> a, List<T> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
