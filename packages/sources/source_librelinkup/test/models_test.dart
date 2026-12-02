import 'dart:convert';

import 'package:source_librelinkup/source_librelinkup.dart';
import 'package:test/test.dart';

import 'fixtures.dart';

Map<String, Object?> _json(String name) =>
    (jsonDecode(fixture(name)) as Map).cast<String, Object?>();

void main() {
  test('a sign-in that succeeds', () {
    final j = _json('login_success');
    final login = parseLogin(0, j['data']) as LluLoggedIn;
    expect(login.userId, '0b1c2d3e-0000-4000-8000-123456789abc');
    expect(login.ticket.token, 'eyJhbGciOiJIUzI1NiJ9.sample.signature');
    expect(
      login.ticket.expires,
      DateTime.fromMillisecondsSinceEpoch(1780000000000, isUtc: true),
    );
  });

  test('a sign-in redirected to a region', () {
    final login = parseLogin(0, _json('login_redirect')['data']);
    expect(login, isA<LluRedirect>().having((r) => r.region, 'region', 'eu'));
  });

  test('a sign-in that needs the terms accepted', () {
    final login = parseLogin(4, _json('login_tou')['data']) as LluStepRequired;
    expect(login.type, 'tou');
    expect(login.token, 'eyJhbGciOiJIUzI1NiJ9.step.signature');
  });

  test('connections with the current value', () {
    final people = parseConnections(_json('connections')['data']);
    expect(people, hasLength(1));
    expect(people.single.patientId, '9f8e7d6c-0000-4000-8000-abcdefabcdef');
    expect(people.single.firstName, 'Alex');
    expect(people.single.current!.mgdl, 128);
    expect(people.single.current!.trendArrow, 4);
    expect(people.single.current!.time, DateTime.utc(2026, 11, 30, 17, 41));
  });

  test('a graph with history and the current value', () {
    final graph = parseGraph(_json('graph')['data']);
    expect(graph.points, hasLength(4));
    expect(graph.points.first.time, DateTime.utc(2026, 11, 30, 17, 25));
    expect(graph.current!.mgdl, 128);
    final readings = mapGraph(
      graph,
      from: DateTime.utc(2026, 11, 30, 17),
      to: DateTime.utc(2026, 11, 30, 18),
    );
    expect(readings, hasLength(4), reason: 'the duplicate point is dropped');
  });

  test('schema drift names the field and no values', () {
    expect(
      () => parseGraph(_json('graph_drift')['data']),
      throwsA(
        isA<LluFormatException>()
            .having((e) => e.field, 'field', 'data.graphData')
            .having((e) => '$e', 'text', isNot(contains('112'))),
      ),
    );
    expect(
      () => parseConnections({'not': 'a list'}),
      throwsA(isA<LluFormatException>()),
    );
    expect(
      () => parseGraph({
        'graphData': [
          {'FactoryTimestamp': '2026-11-30T17:25:00Z', 'ValueInMgPerDl': 1},
        ],
      }),
      throwsA(
        isA<LluFormatException>().having(
          (e) => e.field,
          'field',
          'data.graphData[0].FactoryTimestamp',
        ),
      ),
    );
  });
}
