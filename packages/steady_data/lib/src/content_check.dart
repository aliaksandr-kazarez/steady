import 'content_rules.dart';

final _forbidden = RegExp(ContentRules.forbidden, caseSensitive: false);
final _conditions = RegExp(ContentRules.conditions, caseSensitive: false);
final _sourceUrl = RegExp(ContentRules.sourceUrl);
final _id = RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$');
final _word = RegExp(r"[A-Za-z0-9'’./%-]+");

/// How far downloaded reads may go past the writing limits in
/// [ContentRules]. The publishing check holds new reads to the limits
/// themselves; the slack here lets a later edit of a limit reach phones
/// that are not updated yet. The safety rules have no slack.
const _slack = 2;
const _maxSnacks = 200;

/// What is wrong with downloaded reads (the decoded `snacks.json`), or an
/// empty list when the app may show them.
///
/// Checked: the shape, ids, https `.gov` sources, no forbidden or
/// condition words in any text (titles of cited pages included), no em
/// dashes, and lengths within twice the writing limits. Topics and
/// triggers the app does not know are not errors: [parseSnacks] leaves
/// those reads or triggers out.
List<String> checkContent(Object? data) {
  final errors = <String>[];
  if (data is! Map<String, Object?>) return ['top level must be an object'];
  if (data['schemaVersion'] != 1) errors.add('schemaVersion must be 1');
  final version = data['contentVersion'];
  if (version is! int || version < 1) {
    errors.add('contentVersion must be a whole number of at least 1');
  }
  final sources = data['sources'];
  final snacks = data['snacks'];
  if (sources is! Map<String, Object?> || snacks is! List<Object?>) {
    return [...errors, 'needs "sources" and "snacks"'];
  }
  sources.forEach((id, s) {
    if (s is! Map<String, Object?>) {
      errors.add('source $id must be an object');
      return;
    }
    final url = s['url'];
    if (url is! String || !_sourceUrl.hasMatch(url)) {
      errors.add('source $id: url must be an https .gov link');
    }
    for (final key in const ['name', 'title']) {
      _words(s[key], 'source $id $key', errors);
    }
  });
  if (snacks.isEmpty || snacks.length > _maxSnacks) {
    errors.add('expected 1-$_maxSnacks snacks, got ${snacks.length}');
  }
  final seen = <String>{};
  for (final raw in snacks) {
    if (raw is! Map<String, Object?>) {
      errors.add('each snack must be an object');
      continue;
    }
    final id = raw['id'];
    final where = 'snack $id';
    if (id is! String || !_id.hasMatch(id)) {
      errors.add('$where: id must be kebab-case');
    } else if (!seen.add(id)) {
      errors.add('$where: duplicate id');
    }
    for (final key in const ['title', 'body', 'takeaway']) {
      _words(raw[key], '$where $key', errors);
      final text = raw[key];
      if (text is String && text.contains('—')) {
        errors.add('$where $key: no em dashes');
      }
    }
    final title = raw['title'];
    if (title is String && title.length > ContentRules.titleMaxChars * _slack) {
      errors.add('$where: title too long');
    }
    final body = raw['body'];
    if (body is String && _count(body) > ContentRules.bodyWords.$2 * _slack) {
      errors.add('$where: body too long');
    }
    final takeaway = raw['takeaway'];
    if (takeaway is String &&
        _count(takeaway) > ContentRules.takeawayMaxWords * _slack) {
      errors.add('$where: takeaway too long');
    }
    final ids = raw['sourceIds'];
    if (ids is! List<Object?> || ids.isEmpty) {
      errors.add('$where: needs at least one source');
    } else {
      for (final s in ids) {
        if (s is! String || !sources.containsKey(s)) {
          errors.add('$where: unknown source $s');
        }
      }
    }
  }
  return errors;
}

void _words(Object? text, String where, List<String> errors) {
  if (text is! String || text.isEmpty) {
    errors.add('$where must be a non-empty string');
    return;
  }
  final f = _forbidden.firstMatch(text);
  if (f != null) errors.add("$where: forbidden word '${f.group(0)}'");
  final c = _conditions.firstMatch(text);
  if (c != null) errors.add("$where: condition word '${c.group(0)}'");
}

int _count(String text) => _word.allMatches(text).length;
