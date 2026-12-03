import 'dart:convert';
import 'dart:io';

import 'package:steady_data/steady_data.dart';
import 'package:test/test.dart';

Map<String, Object?> _shipped() =>
    jsonDecode(File('../../content/snacks.json').readAsStringSync())
        as Map<String, Object?>;

Map<String, Object?> _snack(Map<String, Object?> d, [int i = 0]) =>
    (d['snacks']! as List)[i] as Map<String, Object?>;

void main() {
  test('the rules equal content/rules.json', () {
    final rules = jsonDecode(
      File('../../content/rules.json').readAsStringSync(),
    ) as Map<String, Object?>;
    expect(ContentRules.topics, (rules['topics']! as List).toSet());
    expect(ContentRules.triggers, (rules['triggers']! as List).toSet());
    expect(ContentRules.sourceUrl, rules['sourceUrl']);
    expect(ContentRules.forbidden, rules['forbidden']);
    expect(ContentRules.conditions, rules['conditions']);
    expect(ContentRules.bodyWords, (
      (rules['bodyWords']! as List)[0],
      (rules['bodyWords']! as List)[1],
    ));
    expect(ContentRules.titleMaxChars, rules['titleMaxChars']);
    expect(ContentRules.takeawayMaxWords, rules['takeawayMaxWords']);
    expect(ContentRules.snackCount, (
      (rules['snackCount']! as List)[0],
      (rules['snackCount']! as List)[1],
    ));
  });

  test('the shipped reads pass', () {
    expect(checkContent(_shipped()), isEmpty);
  });

  group('refuses', () {
    void refuses(void Function(Map<String, Object?> d) edit, String what) {
      final d = _shipped();
      edit(d);
      expect(checkContent(d), contains(contains(what)));
    }

    test('a forbidden word in a body', () {
      refuses(
        (d) => _snack(d)['body'] = '${_snack(d)['body']} This will cure it.',
        "forbidden word 'cure'",
      );
    });

    test('advice in a takeaway', () {
      refuses(
        (d) => _snack(d, 3)['takeaway'] = 'You should eat less.',
        "forbidden word 'should'",
      );
    });

    test('a condition name in a title', () {
      refuses(
        (d) => _snack(d)['title'] = 'Living with Type 2',
        'condition word',
      );
    });

    test('a condition name in a cited page title', () {
      refuses(
        (d) => ((d['sources']! as Map)['cdc_sleep'] as Map)['title'] =
            'Sleep and Diabetes',
        'condition word',
      );
    });

    test('a source that is not https .gov', () {
      refuses(
        (d) => ((d['sources']! as Map)['cdc_sleep'] as Map)['url'] =
            'https://example.com/sleep',
        'https .gov',
      );
    });

    test('an em dash', () {
      refuses((d) => _snack(d)['title'] = 'Glucose — the basics', 'em dash');
    });

    test('a body far past the limit', () {
      refuses((d) => _snack(d)['body'] = 'word ' * 200, 'body too long');
    });

    test('a missing or old shape', () {
      refuses((d) => d['schemaVersion'] = 2, 'schemaVersion');
      refuses((d) => d.remove('contentVersion'), 'contentVersion');
      refuses((d) => d.remove('snacks'), 'needs');
    });

    test('an unknown source or duplicate id', () {
      refuses((d) => _snack(d)['sourceIds'] = ['nope'], 'unknown source');
      refuses((d) => _snack(d, 1)['id'] = _snack(d)['id'], 'duplicate id');
    });

    test('anything but an object', () {
      expect(checkContent([]), isNotEmpty);
      expect(checkContent(null), isNotEmpty);
    });
  });

  test('unknown topics and triggers are left out, not errors', () {
    final d = _shipped();
    _snack(d)['topic'] = 'from-a-newer-app';
    _snack(d, 1)['triggers'] = ['first_week', 'from_a_newer_app'];
    expect(checkContent(d), isEmpty);
    final json = jsonEncode(d);
    final snacks = parseSnacks(json, knownOnly: true);
    expect(snacks.map((s) => s.id), isNot(contains(_snack(d)['id'])));
    final second = snacks.firstWhere((s) => s.id == _snack(d, 1)['id']);
    expect(second.triggers, ['first_week']);
    expect(parseSnacks(json), hasLength(snacks.length + 1));
  });
}
