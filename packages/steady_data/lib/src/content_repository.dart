import 'dart:convert';

import 'package:steady_core/steady_core.dart';

import 'content_rules.dart';

/// Thrown when `snacks.json` does not have the expected shape.
final class ContentFormatException implements Exception {
  const ContentFormatException(this.message);
  final String message;
  @override
  String toString() => 'ContentFormatException: $message';
}

/// Parses `content/snacks.json` (see `content/README.md`).
///
/// With [knownOnly] (downloaded reads), a read whose topic this app does
/// not know is left out, and triggers it does not know are dropped, so
/// reads written for a newer app never break an older one.
List<Snack> parseSnacks(String json, {bool knownOnly = false}) {
  final Object? root;
  try {
    root = jsonDecode(json);
  } on FormatException catch (e) {
    throw ContentFormatException('not valid JSON: ${e.message}');
  }
  if (root is! Map<String, Object?>) {
    throw const ContentFormatException('top level must be an object');
  }
  final sources = root['sources'];
  final snacks = root['snacks'];
  if (sources is! Map<String, Object?> || snacks is! List<Object?>) {
    throw const ContentFormatException('needs "sources" and "snacks"');
  }
  final byId = <String, SnackSource>{};
  sources.forEach((id, v) {
    if (v is! Map<String, Object?>) {
      throw ContentFormatException('source $id must be an object');
    }
    byId[id] = SnackSource(
      label: '${_str(v, 'name', id)}: ${_str(v, 'title', id)}',
      url: _str(v, 'url', id),
    );
  });
  final seen = <String>{};
  final all = [
    for (final raw in snacks)
      if (raw is Map<String, Object?>)
        _snack(raw, byId, seen)
      else
        throw const ContentFormatException('each snack must be an object'),
  ];
  if (!knownOnly) return all;
  return [
    for (final s in all)
      if (s.topics.every(ContentRules.topics.contains))
        Snack(
          id: s.id,
          title: s.title,
          body: s.body,
          takeaway: s.takeaway,
          topics: s.topics,
          triggers: [
            for (final t in s.triggers)
              if (ContentRules.triggers.contains(t)) t,
          ],
          sources: s.sources,
        ),
  ];
}

Snack _snack(
  Map<String, Object?> m,
  Map<String, SnackSource> sources,
  Set<String> seen,
) {
  final id = _str(m, 'id', 'snack');
  if (!seen.add(id)) throw ContentFormatException('duplicate snack id $id');
  return Snack(
    id: id,
    title: _str(m, 'title', id),
    body: _str(m, 'body', id),
    takeaway: _str(m, 'takeaway', id),
    topics: [_str(m, 'topic', id)],
    triggers: _strings(m, 'triggers', id),
    sources: [
      for (final sid in _strings(m, 'sourceIds', id))
        sources[sid] ??
            (throw ContentFormatException('snack $id: unknown source $sid')),
    ],
  );
}

String _str(Map<String, Object?> m, String key, String where) {
  final v = m[key];
  if (v is String && v.isNotEmpty) return v;
  throw ContentFormatException('$where: "$key" must be a non-empty string');
}

List<String> _strings(Map<String, Object?> m, String key, String where) {
  final v = m[key];
  if (v is List<Object?> && v.every((e) => e is String)) {
    return v.cast<String>();
  }
  throw ContentFormatException('$where: "$key" must be a list of strings');
}

/// The bundled snacks, loaded once on first use from [load] (the app passes
/// a loader that reads the asset; tests pass a string). Order is the file's.
final class JsonContentRepository implements ContentRepository {
  JsonContentRepository(this._load);

  /// For tests and tools: content already in hand.
  JsonContentRepository.fromString(String json) : this(() async => json);

  final Future<String> Function() _load;
  Future<List<Snack>>? _snacks;

  Future<List<Snack>> _ensure() => _snacks ??= _load().then(parseSnacks);

  @override
  Future<List<Snack>> all() => _ensure();

  @override
  Future<Snack?> byId(String id) async {
    for (final s in await _ensure()) {
      if (s.id == id) return s;
    }
    return null;
  }

  @override
  Future<List<Snack>> byTopic(String topic) async => [
    for (final s in await _ensure())
      if (s.topics.contains(topic)) s,
  ];

  @override
  Future<List<Snack>> byTrigger(String trigger) async => [
    for (final s in await _ensure())
      if (s.triggers.contains(trigger)) s,
  ];
}
