import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:source_librelinkup/source_librelinkup.dart';
import 'package:steady_core/steady_core.dart';
import 'package:test/test.dart';

import 'fixtures.dart';

/// Answers each request with the next recorded response.
({LluApi api, List<http.Request> sent}) _replay(List<(int, String)> responses) {
  final sent = <http.Request>[];
  var i = 0;
  final client = MockClient((request) async {
    sent.add(request);
    final (code, body) = responses[i++];
    return http.Response(body, code);
  });
  return (api: LluApi(client: client), sent: sent);
}

Matcher _sourceError(SourceErrorKind kind) =>
    throwsA(isA<SourceException>().having((e) => e.kind, 'kind', kind));

const _auth = LluAuth(region: 'eu', token: 'tok', userId: 'user-1');

void main() {
  test('sign-in follows the region redirect', () async {
    final r = _replay([
      (200, fixture('login_redirect')),
      (200, fixture('login_success')),
    ]);
    final result = await r.api.login('a@b.c', 'pw');
    expect(result.region, 'eu');
    expect(result.login, isA<LluLoggedIn>());
    expect(r.sent.map((s) => s.url.host), [
      'api.libreview.io',
      'api-eu.libreview.io',
    ]);
    expect(jsonDecode(r.sent.last.body), {'email': 'a@b.c', 'password': 'pw'});
    expect(r.sent.first.headers['product'], 'llu.android');
    expect(r.sent.first.headers['version'], isNotEmpty);
    expect(r.sent.first.headers.containsKey('authorization'), isFalse);
  });

  test('a region outside the expected pattern is refused', () async {
    final r = _replay([
      (200, '{"status":0,"data":{"redirect":true,"region":"evil.com/x"}}'),
    ]);
    await expectLater(
      r.api.login('a@b.c', 'pw'),
      _sourceError(SourceErrorKind.unavailable),
    );
    expect(r.sent, hasLength(1));
    expect(LluApi.baseFor('ru').host, 'api.libreview.ru');
    expect(LluApi.baseFor('us').host, 'api-us.libreview.io');
  });

  test('wrong email or password is authFailed', () async {
    final r = _replay([(200, fixture('login_bad_credentials'))]);
    await expectLater(
      r.api.login('a@b.c', 'pw'),
      _sourceError(SourceErrorKind.authFailed),
    );
  });

  test('a lockout and HTTP 429 are rateLimited', () async {
    final locked = _replay([(200, fixture('login_locked'))]);
    await expectLater(
      locked.api.login('a@b.c', 'pw'),
      _sourceError(SourceErrorKind.rateLimited),
    );
    final busy = _replay([(429, '')]);
    await expectLater(
      busy.api.connections(_auth),
      _sourceError(SourceErrorKind.rateLimited),
    );
  });

  test('data requests carry the token and the hashed account id', () async {
    final r = _replay([(200, fixture('connections'))]);
    final result = await r.api.connections(_auth);
    final headers = r.sent.single.headers;
    expect(headers['authorization'], 'Bearer tok');
    expect(
      headers['account-id'],
      // sha256("user-1")
      'c6c289e49e9c05b2145860387b73bcb18df43fb09a1e4a4a9713c76c88bb541b',
    );
    expect(result.value.single.firstName, 'Alex');
    expect(result.ticket!.token, 'eyJhbGciOiJIUzI1NiJ9.renewed.signature');
  });

  test('a refused token is LluTokenRejected, not authFailed', () async {
    final r = _replay([(401, '{"status":2}')]);
    await expectLater(
      r.api.graph(_auth, 'p'),
      throwsA(isA<LluTokenRejected>()),
    );
  });

  test('server errors and non-JSON bodies are unavailable', () async {
    for (final (code, body) in [
      (503, 'Service Unavailable'),
      (200, '<html>maintenance</html>'),
      (403, '{"status":920,"data":{"minimumVersion":"9.0.0"}}'),
    ]) {
      final r = _replay([(code, body)]);
      await expectLater(
        r.api.graph(_auth, 'p'),
        _sourceError(SourceErrorKind.unavailable),
        reason: '$code $body',
      );
    }
  });

  test('no connection is network', () async {
    final api = LluApi(
      client: MockClient((r) async => throw http.ClientException('down')),
    );
    await expectLater(
      api.connections(_auth),
      _sourceError(SourceErrorKind.network),
    );
  });

  test('the graph path escapes the patient id', () async {
    final r = _replay([(200, fixture('graph'))]);
    await r.api.graph(_auth, 'a/b');
    expect(r.sent.single.url.path, '/llu/connections/a%2Fb/graph');
  });

  test('error messages never carry the password or token', () async {
    final r = _replay([(200, fixture('login_bad_credentials'))]);
    try {
      await r.api.login('a@b.c', 'hunter2');
      fail('expected an error');
    } on SourceException catch (e) {
      expect('$e', isNot(contains('hunter2')));
      expect('$e', isNot(contains('a@b.c')));
    }
  });
}
