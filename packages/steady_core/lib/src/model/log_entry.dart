import 'package:meta/meta.dart';

enum ActivityKind { walk, run, cycle, swim, strength, yoga, other }

/// Who created an entry: the person, or an import from Apple Health or
/// Health Connect.
enum EntryOrigin { manual, health }

bool _sameList(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Something on the person's timeline: a meal, an activity or a note.
///
/// [time] is UTC. [utcOffset] is the device's offset from UTC when the entry
/// was made, so the local wall-clock time survives travel.
@immutable
sealed class LogEntry {
  LogEntry({
    required this.id,
    required DateTime time,
    required this.utcOffset,
    this.note,
  }) : time = time.toUtc();

  final String id;
  final DateTime time;
  final Duration utcOffset;
  final String? note;

  /// The wall-clock time where the entry was logged. The result is flagged
  /// UTC but holds local field values; use it for display and day grouping.
  DateTime get wallTime => time.add(utcOffset);
}

final class MealEntry extends LogEntry {
  MealEntry({
    required super.id,
    required super.time,
    required super.utcOffset,
    super.note,
    required this.title,
    this.photoPath,
    List<String> tags = const [],
  }) : tags = List.unmodifiable(tags);

  final String title;

  /// Path of the photo file in app storage, if one was taken.
  final String? photoPath;
  final List<String> tags;

  MealEntry copyWith({
    DateTime? time,
    Duration? utcOffset,
    String? Function()? note,
    String? title,
    String? Function()? photoPath,
    List<String>? tags,
  }) => MealEntry(
    id: id,
    time: time ?? this.time,
    utcOffset: utcOffset ?? this.utcOffset,
    note: note != null ? note() : this.note,
    title: title ?? this.title,
    photoPath: photoPath != null ? photoPath() : this.photoPath,
    tags: tags ?? this.tags,
  );

  @override
  bool operator ==(Object other) =>
      other is MealEntry &&
      other.id == id &&
      other.time == time &&
      other.utcOffset == utcOffset &&
      other.note == note &&
      other.title == title &&
      other.photoPath == photoPath &&
      _sameList(other.tags, tags);

  @override
  int get hashCode => Object.hash(
    id,
    time,
    utcOffset,
    note,
    title,
    photoPath,
    Object.hashAll(tags),
  );

  @override
  String toString() => 'MealEntry($id, ${time.toIso8601String()}, $title)';
}

final class ActivityEntry extends LogEntry {
  ActivityEntry({
    required super.id,
    required super.time,
    required super.utcOffset,
    super.note,
    required this.kind,
    required this.duration,
    this.origin = EntryOrigin.manual,
  });

  final ActivityKind kind;
  final Duration duration;
  final EntryOrigin origin;

  DateTime get end => time.add(duration);

  ActivityEntry copyWith({
    DateTime? time,
    Duration? utcOffset,
    String? Function()? note,
    ActivityKind? kind,
    Duration? duration,
    EntryOrigin? origin,
  }) => ActivityEntry(
    id: id,
    time: time ?? this.time,
    utcOffset: utcOffset ?? this.utcOffset,
    note: note != null ? note() : this.note,
    kind: kind ?? this.kind,
    duration: duration ?? this.duration,
    origin: origin ?? this.origin,
  );

  @override
  bool operator ==(Object other) =>
      other is ActivityEntry &&
      other.id == id &&
      other.time == time &&
      other.utcOffset == utcOffset &&
      other.note == note &&
      other.kind == kind &&
      other.duration == duration &&
      other.origin == origin;

  @override
  int get hashCode =>
      Object.hash(id, time, utcOffset, note, kind, duration, origin);

  @override
  String toString() =>
      'ActivityEntry($id, ${time.toIso8601String()}, ${kind.name})';
}

final class NoteEntry extends LogEntry {
  NoteEntry({
    required super.id,
    required super.time,
    required super.utcOffset,
    required String super.note,
  });

  /// The note text; never null for a [NoteEntry].
  String get text => note!;

  NoteEntry copyWith({DateTime? time, Duration? utcOffset, String? note}) =>
      NoteEntry(
        id: id,
        time: time ?? this.time,
        utcOffset: utcOffset ?? this.utcOffset,
        note: note ?? text,
      );

  @override
  bool operator ==(Object other) =>
      other is NoteEntry &&
      other.id == id &&
      other.time == time &&
      other.utcOffset == utcOffset &&
      other.note == note;

  @override
  int get hashCode => Object.hash(id, time, utcOffset, note);

  @override
  String toString() => 'NoteEntry($id, ${time.toIso8601String()})';
}
