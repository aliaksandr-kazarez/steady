import 'package:bloc/bloc.dart';
import 'package:meta/meta.dart';
import 'package:steady_core/steady_core.dart';

import 'log_copy.dart';
import 'recent_meals.dart';

/// The device's offset from UTC at a moment. Injected so tests can pin it.
typedef UtcOffsetOf = Duration Function(DateTime time);

Duration deviceUtcOffset(DateTime time) => time.toLocal().timeZoneOffset;

enum LogEditorStatus {
  /// Loading the entry being edited.
  loading,
  editing,
  saving,
  saved,
  deleted,

  /// The entry to edit no longer exists.
  notFound,
}

@immutable
final class LogEditorState {
  const LogEditorState({
    this.status = LogEditorStatus.editing,
    this.editingId,
    this.kind = LogKind.meal,
    this.title = '',
    this.portion = Portion.regular,
    this.activity = ActivityKind.walk,
    this.minutes = LogEditorCubit.defaultMinutes,
    this.note = '',
    this.time,
    this.timeLabel = '',
    this.earliest,
    this.latest,
    this.recent = const [],
  });

  final LogEditorStatus status;

  /// Id of the entry being edited; null for a new one.
  final String? editingId;
  final LogKind kind;

  /// Meal title.
  final String title;
  final Portion portion;
  final ActivityKind activity;

  /// Activity duration.
  final int minutes;

  /// Note text.
  final String note;

  /// When it happened (UTC); null means "now", resolved on save.
  final DateTime? time;

  /// The time chip, e.g. "Now, 09:41".
  final String timeLabel;

  /// Bounds for the time picker, local.
  final DateTime? earliest;
  final DateTime? latest;

  /// Meals to fill with one tap, newest first. Empty when editing.
  final List<RecentMeal> recent;

  bool get isNew => editingId == null;

  bool get canSave =>
      status == LogEditorStatus.editing &&
      switch (kind) {
        LogKind.meal => title.trim().isNotEmpty,
        LogKind.activity => minutes > 0,
        LogKind.note => note.trim().isNotEmpty,
      };

  /// Whether the note text already holds [tag].
  bool hasTag(String tag) => _tagPattern(tag).hasMatch(note);

  LogEditorState copyWith({
    LogEditorStatus? status,
    String? Function()? editingId,
    LogKind? kind,
    String? title,
    Portion? portion,
    ActivityKind? activity,
    int? minutes,
    String? note,
    DateTime? Function()? time,
    String? timeLabel,
    DateTime? earliest,
    DateTime? latest,
    List<RecentMeal>? recent,
  }) => LogEditorState(
    status: status ?? this.status,
    editingId: editingId != null ? editingId() : this.editingId,
    kind: kind ?? this.kind,
    title: title ?? this.title,
    portion: portion ?? this.portion,
    activity: activity ?? this.activity,
    minutes: minutes ?? this.minutes,
    note: note ?? this.note,
    time: time != null ? time() : this.time,
    timeLabel: timeLabel ?? this.timeLabel,
    earliest: earliest ?? this.earliest,
    latest: latest ?? this.latest,
    recent: recent ?? this.recent,
  );

  @override
  bool operator ==(Object other) =>
      other is LogEditorState &&
      other.status == status &&
      other.editingId == editingId &&
      other.kind == kind &&
      other.title == title &&
      other.portion == portion &&
      other.activity == activity &&
      other.minutes == minutes &&
      other.note == note &&
      other.time == time &&
      other.timeLabel == timeLabel &&
      other.earliest == earliest &&
      other.latest == latest &&
      _sameList(other.recent, recent);

  @override
  int get hashCode => Object.hash(
    status,
    editingId,
    kind,
    title,
    portion,
    activity,
    minutes,
    note,
    time,
    timeLabel,
    earliest,
    latest,
    Object.hashAll(recent),
  );
}

/// The quick-add and edit sheet for a meal, activity or note.
///
/// Create it, then call [startNew] or [startEdit]. [save] and [delete]
/// write to the [LogRepository]; the sheet closes when the status becomes
/// saved or deleted.
final class LogEditorCubit extends Cubit<LogEditorState> {
  LogEditorCubit({
    required this.logs,
    required this.clock,
    IdGenerator? ids,
    UtcOffsetOf? offsetOf,
  }) : ids = ids ?? randomId,
       offsetOf = offsetOf ?? deviceUtcOffset,
       super(const LogEditorState(status: LogEditorStatus.loading));

  final LogRepository logs;
  final Clock clock;
  final IdGenerator ids;
  final UtcOffsetOf offsetOf;

  static const defaultMinutes = 30;
  static const minuteStep = 5;
  static const maxMinutes = 600;

  /// How far back the time picker goes.
  static const pickerWindow = Duration(days: 7);

  /// How far back recent meals are looked up.
  static const recentWindow = Duration(days: 30);

  LogEntry? _original;

  /// Starts a new entry of [kind], at "now" unless a past [time] is given
  /// (a rise picked on the chart, or a past day in view).
  Future<void> startNew({LogKind kind = LogKind.meal, DateTime? time}) async {
    final now = clock();
    final entries = await logs.range(
      now.subtract(recentWindow).toUtc(),
      now.add(const Duration(minutes: 1)).toUtc(),
    );
    if (isClosed) return;
    final at = time != null && time.isBefore(now) ? _minute(time) : null;
    _emit(LogEditorState(kind: kind, time: at, recent: recentMeals(entries)));
  }

  /// Loads the entry with [id] for editing.
  Future<void> startEdit(String id) async {
    final e = await logs.byId(id);
    if (isClosed) return;
    _original = e;
    switch (e) {
      case null:
        emit(state.copyWith(status: LogEditorStatus.notFound));
      case MealEntry():
        _emit(
          LogEditorState(
            editingId: e.id,
            kind: LogKind.meal,
            title: e.title,
            portion: PortionTag.read(e.tags),
            time: e.time,
          ),
        );
      case ActivityEntry():
        _emit(
          LogEditorState(
            editingId: e.id,
            kind: LogKind.activity,
            activity: e.kind,
            minutes: e.duration.inMinutes,
            time: e.time,
          ),
        );
      case NoteEntry():
        _emit(
          LogEditorState(
            editingId: e.id,
            kind: LogKind.note,
            note: e.text,
            time: e.time,
          ),
        );
    }
  }

  /// Switches what is being logged. Only for a new entry.
  void setKind(LogKind kind) {
    if (!state.isNew) return;
    _emit(state.copyWith(kind: kind));
  }

  void setTitle(String title) => _emit(state.copyWith(title: title));

  void pickRecent(RecentMeal meal) => _emit(state.copyWith(title: meal.title));

  void setPortion(Portion p) => _emit(state.copyWith(portion: p));

  void setActivity(ActivityKind kind) => _emit(state.copyWith(activity: kind));

  void moreMinutes() => _emit(
    state.copyWith(
      minutes: (state.minutes + minuteStep).clamp(minuteStep, maxMinutes),
    ),
  );

  void lessMinutes() => _emit(
    state.copyWith(
      minutes: (state.minutes - minuteStep).clamp(minuteStep, maxMinutes),
    ),
  );

  void setNote(String note) => _emit(state.copyWith(note: note));

  /// Adds [tag] to the note text, or removes it when it is already there.
  void toggleTag(String tag) {
    final note = state.note;
    if (state.hasTag(tag)) {
      final next = note
          .replaceAll(_tagPattern(tag, withSeparator: true), '')
          .replaceFirst(RegExp(r'^\s*,\s*'), '')
          .trim();
      _emit(state.copyWith(note: next));
    } else {
      final t = note.trimRight();
      _emit(state.copyWith(note: t.isEmpty ? tag : '$t, $tag'));
    }
  }

  /// Sets when it happened. Times in the future become now; times before
  /// [LogEditorState.earliest] are moved to it.
  void setTime(DateTime time) {
    final now = clock();
    var t = time;
    if (t.isAfter(now)) t = now;
    final earliest = state.earliest ?? now.subtract(pickerWindow);
    if (t.isBefore(earliest)) t = earliest;
    _emit(state.copyWith(time: () => _minute(t)));
  }

  static DateTime _minute(DateTime t) {
    final u = t.toUtc();
    return DateTime.utc(u.year, u.month, u.day, u.hour, u.minute);
  }

  /// Writes the entry. Does nothing unless [LogEditorState.canSave].
  Future<void> save() async {
    if (!state.canSave) return;
    final s = state;
    emit(s.copyWith(status: LogEditorStatus.saving));
    final time = (s.time ?? clock()).toUtc();
    final original = _original;
    // Keep the offset the entry was logged with unless its time moved.
    final offset = original != null && original.time == time
        ? original.utcOffset
        : offsetOf(time);
    final id = s.editingId ?? ids();
    final LogEntry entry = switch (s.kind) {
      LogKind.meal => MealEntry(
        id: id,
        time: time,
        utcOffset: offset,
        note: original is MealEntry ? original.note : null,
        title: s.title.trim(),
        photoPath: original is MealEntry ? original.photoPath : null,
        tags: PortionTag.write(
          original is MealEntry ? original.tags : const [],
          s.portion,
        ),
      ),
      LogKind.activity => ActivityEntry(
        id: id,
        time: time,
        utcOffset: offset,
        note: original is ActivityEntry ? original.note : null,
        kind: s.activity,
        duration: Duration(minutes: s.minutes),
        origin: original is ActivityEntry
            ? original.origin
            : EntryOrigin.manual,
      ),
      LogKind.note => NoteEntry(
        id: id,
        time: time,
        utcOffset: offset,
        note: s.note.trim(),
      ),
    };
    await logs.save(entry);
    if (!isClosed) emit(state.copyWith(status: LogEditorStatus.saved));
  }

  /// Deletes the entry being edited.
  Future<void> delete() async {
    final id = state.editingId;
    if (id == null) return;
    await logs.delete(id);
    if (!isClosed) emit(state.copyWith(status: LogEditorStatus.deleted));
  }

  /// Emits [s] with the time chip and picker bounds for the current clock.
  void _emit(LogEditorState s) {
    final now = clock();
    final today = _wall(now);
    final time = s.time;
    final label = time == null
        ? LogCopy.timeChip(today, today, now: true)
        : LogCopy.timeChip(_wall(time), today);
    // An entry older than the picker window keeps its time pickable.
    final floor = now.subtract(pickerWindow);
    final earliest = time != null && time.isBefore(floor)
        ? time.toLocal()
        : floor;
    emit(s.copyWith(timeLabel: label, earliest: earliest, latest: now));
  }

  DateTime _wall(DateTime t) => t.toUtc().add(offsetOf(t));
}

RegExp _tagPattern(String tag, {bool withSeparator = false}) => RegExp(
  '${withSeparator ? r'(,\s*)?' : ''}\\b${RegExp.escape(tag)}\\b',
  caseSensitive: false,
);

bool _sameList<T>(List<T> a, List<T> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
