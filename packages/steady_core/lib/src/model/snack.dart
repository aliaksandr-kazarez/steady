import 'package:meta/meta.dart';

/// Where a snack's facts come from, shown as a "Based on" line.
@immutable
final class SnackSource {
  const SnackSource({required this.label, required this.url});

  final String label;
  final String url;

  @override
  bool operator ==(Object other) =>
      other is SnackSource && other.label == label && other.url == url;

  @override
  int get hashCode => Object.hash(label, url);
}

/// A short educational read. The JSON schema and the texts belong to the
/// Learn piece; this is the shape the rest of the app sees.
@immutable
final class Snack {
  Snack({
    required this.id,
    required this.title,
    required this.body,
    this.takeaway = '',
    List<String> topics = const [],
    List<String> triggers = const [],
    List<SnackSource> sources = const [],
  }) : topics = List.unmodifiable(topics),
       triggers = List.unmodifiable(triggers),
       sources = List.unmodifiable(sources);

  final String id;
  final String title;

  /// Paragraphs separated by a blank line.
  final String body;

  /// One short line to remember; may be empty.
  final String takeaway;

  /// Topic slugs, for example `meals` or `sleep`.
  final List<String> topics;

  /// Context slugs that make this snack relevant, for example
  /// `first_spike` or `overnight_low`.
  final List<String> triggers;
  final List<SnackSource> sources;

  @override
  bool operator ==(Object other) => other is Snack && other.id == id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => 'Snack($id)';
}
