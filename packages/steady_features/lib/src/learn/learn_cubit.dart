import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:meta/meta.dart';
import 'package:steady_core/steady_core.dart';

import '../copy/range_copy.dart';

/// Display names for the topic slugs used in `content/snacks.json`.
const snackTopicNames = <String, String>{
  'basics': 'Basics',
  'cgm': 'Your sensor',
  'food': 'Food',
  'movement': 'Movement',
  'sleep': 'Sleep',
  'stress': 'Stress and illness',
  'highs': 'Highs',
  'lows': 'Lows',
  'appointments': 'Appointments',
};

String snackTopicName(String slug) => snackTopicNames[slug] ?? slug;

/// The reads of one topic, in file order.
@immutable
final class LibrarySection {
  const LibrarySection({required this.topic, required this.snacks});

  final String topic;
  final List<Snack> snacks;

  String get name => snackTopicName(topic);
}

/// Pages about Steady itself. The Library lists them first, under
/// [header], and they count as reads: opening one marks [readId].
enum SteadyGuide {
  about('What Steady is'),
  methodology('How the numbers are worked out');

  const SteadyGuide(this.title);

  final String title;

  /// The mark kept in the read progress store, next to snack ids.
  String get readId => 'steady.$name';

  static const header = 'About Steady';

  /// Written like the Learn reads (see `content/README.md`): short plain
  /// paragraphs split by a blank line, a one-line takeaway, and what the
  /// page is based on.
  String get body => switch (this) {
    about =>
      'Steady is a free, open-source companion for people who wear a '
          'continuous glucose monitor. It reads the glucose your sensor\'s '
          'app saves to Apple Health or Health Connect and shows it next to '
          'your meals, movement and sleep.\n\n'
          'It does not connect to your sensor or any other device, and it '
          'gives no alerts. It is a way to look at your own data and learn '
          'what it shows. It is not a medical device.',
    methodology =>
      'Every number in Steady comes from your sensor\'s readings, worked '
          'out with formulas that are published and open to check. The '
          'glucose bands follow the international consensus on time in '
          'range.\n\n'
          'Readings are kept in mg/dL. In mmol/L they are the same readings '
          'divided by 18.018. Below, each number is explained with the '
          'target range you have set.',
  };

  String get takeaway => switch (this) {
    about =>
      'Steady explains your glucose data. Decisions stay with you and your '
          'care team.',
    methodology =>
      'The numbers describe what your sensor recorded, worked out the '
          'same way every day.',
  };

  List<SourceLinkLine> get sources => switch (this) {
    about => const [
      (
        label: 'Steady source code (MIT license)',
        url: 'https://github.com/aliaksandr-kazarez/steady',
      ),
    ],
    methodology => const [
      (
        label:
            'International consensus on time in range (Battelino et al., '
            '2019)',
        url: RangeCopy.consensusUrl,
      ),
      (
        label: 'Glucose management indicator (Bergenstal et al., 2018)',
        url: 'https://doi.org/10.2337/dc18-1581',
      ),
    ],
  };
}

/// The Library: Steady's own pages, every read by topic, and which ones
/// have been opened.
@immutable
final class LibraryState {
  const LibraryState({
    this.loaded = false,
    this.failed = false,
    this.sections = const [],
    this.readIds = const {},
  });

  /// False until the content and the read marks have been read once.
  final bool loaded;

  /// The content could not be read.
  final bool failed;

  /// Topics in the order of [snackTopicNames]; each read is listed once,
  /// under its first topic.
  final List<LibrarySection> sections;
  final Set<String> readIds;

  /// The pages about Steady, listed before the topics.
  List<SteadyGuide> get guides => SteadyGuide.values;

  /// Zero until loaded, so an empty or failed Library counts nothing.
  int get total => sections.isEmpty
      ? 0
      : guides.length + sections.fold(0, (n, s) => n + s.snacks.length);

  int get readCount {
    if (sections.isEmpty) return 0;
    var n = guides.where(isGuideRead).length;
    for (final s in sections) {
      for (final snack in s.snacks) {
        if (readIds.contains(snack.id)) n++;
      }
    }
    return n;
  }

  /// 0 to 1.
  double get progress => total == 0 ? 0 : readCount / total;

  bool isRead(Snack s) => readIds.contains(s.id);

  bool isGuideRead(SteadyGuide g) => readIds.contains(g.readId);

  /// "12 of 33", for the Settings row.
  String get countText => '$readCount of $total';

  /// "12 of 33 read", or "All 33 read".
  String get progressText =>
      total > 0 && readCount == total ? 'All $total read' : '$countText read';

  @override
  bool operator ==(Object other) =>
      other is LibraryState &&
      other.loaded == loaded &&
      other.failed == failed &&
      other.total == total &&
      other.readIds.length == readIds.length &&
      other.readIds.containsAll(readIds);

  @override
  int get hashCode => Object.hash(loaded, failed, total, readIds.length);
}

/// State of the Library screen and of its row in Settings.
final class LibraryCubit extends Cubit<LibraryState> {
  LibraryCubit({required this.content, required this.reads})
    : super(const LibraryState());

  final ContentRepository content;
  final ReadProgressStore reads;
  StreamSubscription<Map<String, DateTime>>? _sub;
  List<LibrarySection>? _sections;
  Set<String>? _readIds;

  Future<void> load() async {
    _sub ??= reads.watch().listen((r) {
      _readIds = r.keys.toSet();
      _emit();
    });
    try {
      _sections = _group(await content.all());
      _emit();
    } on Object {
      if (!isClosed) emit(const LibraryState(loaded: true, failed: true));
    }
  }

  void _emit() {
    final sections = _sections, readIds = _readIds;
    if (isClosed || sections == null || readIds == null) return;
    emit(LibraryState(loaded: true, sections: sections, readIds: readIds));
  }

  static List<LibrarySection> _group(List<Snack> snacks) {
    final byTopic = <String, List<Snack>>{};
    for (final s in snacks) {
      final topic = s.topics.isEmpty ? 'basics' : s.topics.first;
      (byTopic[topic] ??= []).add(s);
    }
    return [
      for (final slug in snackTopicNames.keys)
        if (byTopic[slug] case final list?)
          LibrarySection(topic: slug, snacks: list),
      for (final e in byTopic.entries)
        if (!snackTopicNames.containsKey(e.key))
          LibrarySection(topic: e.key, snacks: e.value),
    ];
  }

  @override
  Future<void> close() async {
    await _sub?.cancel();
    return super.close();
  }
}
