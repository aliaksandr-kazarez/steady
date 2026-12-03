import 'dart:convert';
import 'dart:io';

import 'package:cryptography/dart.dart';
import 'package:cryptography/cryptography.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:steady_core/steady_core.dart' show ContentRepository;
import 'package:steady_core/testing.dart';
import 'package:steady_data/steady_data.dart';
import 'package:test/test.dart';

String get _shippedJson => File('../../content/snacks.json').readAsStringSync();

/// The shipped reads with another version and, optionally, an edit.
String _reads(int version, [void Function(Map<String, Object?>)? edit]) {
  final d = jsonDecode(_shippedJson) as Map<String, Object?>;
  d['contentVersion'] = version;
  final first = (d['snacks']! as List).first as Map<String, Object?>;
  first['title'] = 'Version $version';
  edit?.call(d);
  return jsonEncode(d);
}

/// A throwaway signer for tests.
final class _Signer {
  _Signer._(this._pair, this.hex);

  static Future<_Signer> create(int seed) async {
    final pair = await DartEd25519().newKeyPairFromSeed(List.filled(32, seed));
    final pub = await pair.extractPublicKey();
    final hex = pub.bytes.map((b) => b.toRadixString(16).padLeft(2, '0'));
    return _Signer._(pair, hex.join());
  }

  final SimpleKeyPair _pair;
  final String hex;

  Future<String> sign(String text) async {
    final sig = await DartEd25519().sign(utf8.encode(text), keyPair: _pair);
    return base64.encode(sig.bytes);
  }
}

/// A fake site: what it serves, and what it was asked.
final class _Site {
  String? json;
  String? sig;
  int status = 200;
  final requests = <http.Request>[];

  late final client = MockClient((req) async {
    requests.add(req);
    if (status != 200) return http.Response('', status);
    final body = req.url.path.endsWith('.sig') ? sig : json;
    if (body == null) return http.Response('', 404);
    return http.Response.bytes(utf8.encode(body), 200);
  });

  Future<void> publish(_Signer signer, String reads) async {
    json = reads;
    sig = await signer.sign(reads);
  }
}

void main() {
  late _Signer signer;
  late _Signer stranger;
  late _Site site;
  late InMemorySecretStore cache;
  late DateTime now;
  var bundled = _reads(1);

  setUpAll(() async {
    signer = await _Signer.create(7);
    stranger = await _Signer.create(9);
  });

  setUp(() {
    site = _Site();
    cache = InMemorySecretStore();
    now = DateTime.utc(2026, 12, 3, 9);
    bundled = _reads(1);
  });

  UpdatableContentRepository repo() => UpdatableContentRepository(
    bundled: () async => bundled,
    cache: cache,
    verifier: ContentVerifier([signer.hex]),
  );

  ContentUpdater updater(UpdatableContentRepository r) =>
      ContentUpdater(client: site.client, repository: r, clock: () => now);

  Future<String> firstTitle(ContentRepository r) async =>
      (await r.all()).first.title;

  test('uses the bundled reads before any download', () async {
    expect(await firstTitle(repo()), 'Version 1');
  });

  test('takes newer signed reads, and keeps them for the next start', () async {
    await site.publish(signer, _reads(2));
    final r = repo();
    final result = await updater(r).run();
    expect(result.outcome, ContentUpdateOutcome.updated);
    expect(await firstTitle(r), 'Version 2');
    expect(await firstTitle(repo()), 'Version 2');
  });

  test('asks plainly: no query, no cookies, no extra headers', () async {
    await site.publish(signer, _reads(2));
    await updater(repo()).run();
    expect(site.requests.map((r) => r.url.toString()), [
      '$remoteContentUrl.sig',
      '$remoteContentUrl',
    ]);
    for (final r in site.requests) {
      expect(r.method, 'GET');
      expect(r.url.query, isEmpty);
      expect(r.headers, isEmpty);
    }
  });

  test('fetches only the signature when it has not changed', () async {
    await site.publish(signer, _reads(2));
    final r = repo();
    await updater(r).run();
    now = now.add(const Duration(days: 2));
    site.requests.clear();
    final result = await updater(r).run();
    expect(result.outcome, ContentUpdateOutcome.unchanged);
    expect(site.requests, hasLength(1));
  });

  test('checks at most once a day', () async {
    await site.publish(signer, _reads(2));
    final r = repo();
    await updater(r).run();
    await site.publish(signer, _reads(3));
    now = now.add(const Duration(hours: 23));
    expect((await updater(r).run()).outcome, ContentUpdateOutcome.tooSoon);
    now = now.add(const Duration(hours: 2));
    expect((await updater(r).run()).outcome, ContentUpdateOutcome.updated);
    expect(await firstTitle(r), 'Version 3');
  });

  group('rejects and keeps what it had', () {
    Future<void> rejected(String reason) async {
      final r = repo();
      final result = await updater(r).run();
      expect(result.outcome, ContentUpdateOutcome.rejected);
      expect(result.detail, contains(reason));
      expect(await firstTitle(r), 'Version 1');
      expect(await firstTitle(repo()), 'Version 1');
    }

    test('reads signed by another key', () async {
      await site.publish(stranger, _reads(2));
      await rejected('bad signature');
    });

    test('reads changed after signing', () async {
      await site.publish(signer, _reads(2));
      site.json = site.json!.replaceFirst('Version 2', 'Version 9');
      await rejected('bad signature');
    });

    test('a garbled signature', () async {
      await site.publish(signer, _reads(2));
      site.sig = 'not base64!';
      await rejected('bad signature');
    });

    test('signed reads that fail the safety rules', () async {
      await site.publish(
        signer,
        _reads(2, (d) {
          final s = (d['snacks']! as List)[2] as Map<String, Object?>;
          s['takeaway'] = 'You should skip dinner.';
        }),
      );
      await rejected("forbidden word 'should'");
    });

    test('an older or equal version (a replayed file)', () async {
      bundled = _reads(5);
      await site.publish(signer, _reads(4));
      final r = repo();
      final result = await updater(r).run();
      expect(result.outcome, ContentUpdateOutcome.rejected);
      expect(result.detail, contains('not newer'));
      expect(await firstTitle(r), 'Version 5');
    });
  });

  test('a network failure changes nothing and is tried again', () async {
    await site.publish(signer, _reads(2));
    site.status = 503;
    final r = repo();
    expect((await updater(r).run()).outcome, ContentUpdateOutcome.failed);
    expect(await firstTitle(r), 'Version 1');
    site.status = 200;
    expect((await updater(r).run()).outcome, ContentUpdateOutcome.updated);
  });

  test('a missing file on the site fails quietly', () async {
    expect((await updater(repo()).run()).outcome, ContentUpdateOutcome.failed);
  });

  test('refuses an oversized response', () async {
    await site.publish(signer, _reads(2));
    final r = repo();
    final u = ContentUpdater(
      client: site.client,
      repository: r,
      clock: () => now,
      maxBytes: 1000,
    );
    expect((await u.run()).outcome, ContentUpdateOutcome.failed);
  });

  test('a saved file changed on the phone is ignored at start', () async {
    await site.publish(signer, _reads(2));
    await updater(repo()).run();
    final saved = await cache.read('content.json');
    await cache.write('content.json', saved!.replaceFirst('Version 2', 'X'));
    expect(await firstTitle(repo()), 'Version 1');
  });

  test('an app update with newer bundled reads wins over a download', () async {
    await site.publish(signer, _reads(2));
    await updater(repo()).run();
    bundled = _reads(3);
    expect(await firstTitle(repo()), 'Version 3');
  });

  group('the published reads', () {
    test('carry a signature from a key the app trusts', () async {
      expect(contentSigners, isNotEmpty);
      final sig = File('../../content/snacks.json.sig').readAsStringSync();
      final ok = await ContentVerifier(contentSigners)
          .verify(File('../../content/snacks.json').readAsBytesSync(), sig);
      expect(
        ok,
        isTrue,
        reason:
            'content/snacks.json.sig must be the maintainers\' signature of '
            'the exact bytes of content/snacks.json',
      );
    });

    test('pass the checks the app applies to downloads', () {
      expect(readDownloadedContent(_shippedJson).snacks, isNotEmpty);
    });
  });
}
