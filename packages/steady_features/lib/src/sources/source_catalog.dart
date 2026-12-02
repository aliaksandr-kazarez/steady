import 'package:meta/meta.dart';
import 'package:steady_core/steady_core.dart';

/// One glucose source the person can pick, with the words used to offer it.
@immutable
final class SourceOption {
  const SourceOption({
    required this.source,
    required this.name,
    required this.description,
    this.tag,
  });

  final GlucoseSource source;

  /// e.g. "Apple Health".
  final String name;

  /// One sentence on what connecting it does.
  final String description;

  /// Short label beside the name, e.g. "Recommended" or "Sample data".
  final String? tag;

  SourceId get id => source.id;
}

/// The glucose sources this build offers, best first. Built once in the
/// composition root; source pieces register by adding an option there.
final class SourceCatalog {
  SourceCatalog(List<SourceOption> options)
    : options = List.unmodifiable(options) {
    final ids = {for (final o in options) o.id};
    if (ids.length != options.length) {
      throw ArgumentError('Two catalog options share a source id');
    }
  }

  final List<SourceOption> options;

  SourceOption? byId(SourceId? id) {
    if (id == null) return null;
    for (final o in options) {
      if (o.id == id) return o;
    }
    return null;
  }
}
