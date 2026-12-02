import 'dart:io';

import 'package:steady_data/steady_data.dart';
import 'package:test/test.dart';

String get _shipped => File('../../content/snacks.json').readAsStringSync();

void main() {
  group('the shipped content', () {
    late JsonContentRepository repo;
    setUp(() => repo = JsonContentRepository.fromString(_shipped));

    test('loads 30 to 40 snacks with sources', () async {
      final all = await repo.all();
      expect(all.length, inInclusiveRange(30, 40));
      for (final s in all) {
        expect(s.title, isNotEmpty);
        expect(s.body, isNotEmpty);
        expect(s.takeaway, isNotEmpty);
        expect(s.topics, hasLength(1));
        expect(s.sources, isNotEmpty, reason: s.id);
        for (final src in s.sources) {
          expect(src.url, startsWith('https://'));
          expect(src.label, contains(': '));
        }
      }
    });

    test('ids are unique and byId finds them', () async {
      final all = await repo.all();
      expect({for (final s in all) s.id}, hasLength(all.length));
      expect((await repo.byId('time-in-range'))?.title, isNotNull);
      expect(await repo.byId('nope'), isNull);
    });

    test('byTopic and byTrigger filter', () async {
      final food = await repo.byTopic('food');
      expect(food, isNotEmpty);
      expect(food.every((s) => s.topics.contains('food')), isTrue);
      final spikes = await repo.byTrigger('after_meal_spike');
      expect(spikes, isNotEmpty);
      expect(await repo.byTrigger('made_up'), isEmpty);
    });
  });

  group('bad content', () {
    Future<void> rejects(String json, String fragment) => expectLater(
      JsonContentRepository.fromString(json).all(),
      throwsA(
        isA<ContentFormatException>().having(
          (e) => e.message,
          'message',
          contains(fragment),
        ),
      ),
    );

    test('not JSON', () => rejects('{', 'not valid JSON'));
    test('wrong top level', () => rejects('[]', 'top level'));
    test('missing snacks', () => rejects('{"sources":{}}', 'needs'));
    test(
      'unknown source',
      () => rejects(
        '{"sources":{},"snacks":[{"id":"a","title":"t","body":"b",'
            '"takeaway":"k","topic":"food","triggers":[],"sourceIds":["x"]}]}',
        'unknown source x',
      ),
    );
    test(
      'duplicate id',
      () => rejects(
        '{"sources":{},"snacks":['
            '{"id":"a","title":"t","body":"b","takeaway":"k","topic":"food",'
            '"triggers":[],"sourceIds":[]},'
            '{"id":"a","title":"t","body":"b","takeaway":"k","topic":"food",'
            '"triggers":[],"sourceIds":[]}]}',
        'duplicate',
      ),
    );
  });
}
