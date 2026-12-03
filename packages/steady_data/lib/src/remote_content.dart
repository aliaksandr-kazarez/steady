import 'dart:async';
import 'dart:convert';

import 'package:cryptography/dart.dart';
import 'package:cryptography/cryptography.dart';
import 'package:http/http.dart' as http;
import 'package:steady_core/steady_core.dart';

import 'content_check.dart';
import 'content_repository.dart';

/// Where the app looks for newer Learn reads: the project's site, which
/// publishes `content/snacks.json` and its signature on every merge. `v1`
/// is the schema version; a new shape is published next to it as `v2`.
final remoteContentUrl = Uri.parse(
  'https://steady-hq.github.io/steady/content/v1/snacks.json',
);

/// The Ed25519 public keys (hex) whose signature downloaded reads must
/// carry. The private half is kept by the maintainers, outside this
/// repository, so whoever can change the site still cannot change what
/// the app shows. A new key is added here before content is signed with
/// it.
const contentSigners = <String>[
  '7675fa003c3e0e0ee739664199e3e7985df86578b44fec05ba05a8a1905d7458',
];

/// Checks the detached Ed25519 signature of downloaded reads.
final class ContentVerifier {
  ContentVerifier(Iterable<String> signersHex)
    : _keys = [
        for (final hex in signersHex)
          SimplePublicKey(_hexBytes(hex), type: KeyPairType.ed25519),
      ];

  final List<SimplePublicKey> _keys;
  final _ed25519 = DartEd25519();

  /// Whether [signatureBase64] is a signature of exactly [bytes] by one of
  /// the signers. Malformed input is simply not valid.
  Future<bool> verify(List<int> bytes, String signatureBase64) async {
    final List<int> sig;
    try {
      sig = base64.decode(signatureBase64.trim());
    } on FormatException {
      return false;
    }
    if (sig.length != 64) return false;
    for (final key in _keys) {
      if (await _ed25519.verify(
        bytes,
        signature: Signature(sig, publicKey: key),
      )) {
        return true;
      }
    }
    return false;
  }

  static List<int> _hexBytes(String hex) {
    if (hex.length != 64) throw ArgumentError('an Ed25519 key is 32 bytes');
    return [
      for (var i = 0; i < 64; i += 2)
        int.parse(hex.substring(i, i + 2), radix: 16),
    ];
  }
}

/// Reads ready to show, with the version they carry.
final class ContentBundle {
  const ContentBundle(this.version, this.snacks);

  /// `contentVersion` of the file; 0 for a file without one.
  final int version;
  final List<Snack> snacks;
}

/// Thrown when downloaded reads may not be shown.
final class ContentRejected implements Exception {
  const ContentRejected(this.reason);
  final String reason;
  @override
  String toString() => 'ContentRejected: $reason';
}

/// Decodes, checks ([checkContent]) and parses downloaded reads. The
/// signature is checked separately, on the raw bytes.
ContentBundle readDownloadedContent(String json) {
  final Object? data;
  try {
    data = jsonDecode(json);
  } on FormatException {
    throw const ContentRejected('not valid JSON');
  }
  final errors = checkContent(data);
  if (errors.isNotEmpty) throw ContentRejected(errors.first);
  final snacks = parseSnacks(json, knownOnly: true);
  if (snacks.isEmpty) throw const ContentRejected('no reads the app knows');
  return ContentBundle((data as Map)['contentVersion'] as int, snacks);
}

/// The bundled reads (trusted: they shipped inside the app).
ContentBundle readBundledContent(String json) {
  final data = jsonDecode(json);
  final v = data is Map ? data['contentVersion'] : null;
  return ContentBundle(v is int ? v : 0, parseSnacks(json));
}

/// Keys in the cache store.
abstract final class _Cache {
  static const json = 'content.json';
  static const signature = 'content.sig';
  static const checkedAt = 'content.checkedAt';
}

/// The Learn reads: the newest signed download that passed every check,
/// else the reads bundled with the app.
///
/// A saved download is verified again on every start, so a changed file on
/// the phone is ignored, and it is used only while it is newer than the
/// bundled reads (an app update with newer reads wins).
final class UpdatableContentRepository implements ContentRepository {
  UpdatableContentRepository({
    required this.bundled,
    required this.cache,
    required this.verifier,
    void Function(String message)? log,
  }) : _log = log ?? ((_) {});

  /// Reads the bundled `snacks.json`.
  final Future<String> Function() bundled;

  /// Where the last good download is kept (a small file in the app's
  /// storage).
  final SecretStore cache;
  final ContentVerifier verifier;
  final void Function(String) _log;
  Future<ContentBundle>? _current;

  Future<ContentBundle> _ensure() => _current ??= _load();

  Future<ContentBundle> _load() async {
    final shipped = readBundledContent(await bundled());
    try {
      final json = await cache.read(_Cache.json);
      final sig = await cache.read(_Cache.signature);
      if (json == null || sig == null) return shipped;
      if (!await verifier.verify(utf8.encode(json), sig)) {
        _log('saved reads: bad signature, using bundled');
        return shipped;
      }
      final saved = readDownloadedContent(json);
      if (saved.version <= shipped.version) return shipped;
      return saved;
    } on Object catch (e) {
      _log('saved reads ignored: $e');
      return shipped;
    }
  }

  /// The version of the reads in use.
  Future<int> version() async => (await _ensure()).version;

  /// The raw signature of the saved download, if any.
  Future<String?> savedSignature() => cache.read(_Cache.signature);

  /// Uses [bundle] from now on and keeps its file for later starts.
  Future<void> adopt(ContentBundle bundle, String json, String sig) async {
    await cache.write(_Cache.json, json);
    await cache.write(_Cache.signature, sig);
    _current = Future.value(bundle);
  }

  @override
  Future<List<Snack>> all() async => (await _ensure()).snacks;

  @override
  Future<Snack?> byId(String id) async {
    for (final s in await all()) {
      if (s.id == id) return s;
    }
    return null;
  }

  @override
  Future<List<Snack>> byTopic(String topic) async => [
    for (final s in await all())
      if (s.topics.contains(topic)) s,
  ];

  @override
  Future<List<Snack>> byTrigger(String trigger) async => [
    for (final s in await all())
      if (s.triggers.contains(trigger)) s,
  ];
}

/// What one check for newer reads did.
enum ContentUpdateOutcome {
  /// Checked less than a day ago; nothing fetched.
  tooSoon,

  /// The published signature is the one already in use.
  unchanged,

  /// Newer reads are in use now.
  updated,

  /// Fetched, but not used (bad signature, failed a check, not newer).
  rejected,

  /// The network or the site failed; tried again next time.
  failed,
}

final class ContentUpdateResult {
  const ContentUpdateResult(this.outcome, [this.detail = '']);
  final ContentUpdateOutcome outcome;
  final String detail;
  @override
  String toString() =>
      detail.isEmpty ? outcome.name : '${outcome.name}: $detail';
}

/// Fetches newer Learn reads from [url], at most once per [every].
///
/// First the small signature file (`<url>.sig`): when it equals the saved
/// one nothing else is fetched. Otherwise the reads, which are used only
/// if the signature verifies, [checkContent] passes and their
/// `contentVersion` is higher than the reads in use. The requests are
/// plain GETs: no cookies, no identifiers, no query.
final class ContentUpdater {
  ContentUpdater({
    http.Client? client,
    required this.repository,
    required this.clock,
    Uri? url,
    this.every = const Duration(days: 1),
    this.timeout = const Duration(seconds: 15),
    this.maxBytes = 512 * 1024,
  }) : client = client ?? http.Client(),
       url = url ?? remoteContentUrl;

  final http.Client client;
  final UpdatableContentRepository repository;
  final Clock clock;
  final Uri url;
  final Duration every;
  final Duration timeout;

  /// Larger responses are refused.
  final int maxBytes;

  Uri get signatureUrl => url.replace(path: '${url.path}.sig');

  Future<ContentUpdateResult> run() async {
    final cache = repository.cache;
    final last = DateTime.tryParse(await cache.read(_Cache.checkedAt) ?? '');
    final now = clock();
    if (last != null && now.difference(last) < every && !now.isBefore(last)) {
      return const ContentUpdateResult(ContentUpdateOutcome.tooSoon);
    }
    final String sig;
    final List<int> bytes;
    try {
      sig = utf8.decode(await _get(signatureUrl)).trim();
      if (sig.isNotEmpty && sig == await repository.savedSignature()) {
        await _checked(now);
        return const ContentUpdateResult(ContentUpdateOutcome.unchanged);
      }
      bytes = await _get(url);
    } on Object catch (e) {
      return ContentUpdateResult(ContentUpdateOutcome.failed, '$e');
    }
    await _checked(now);
    if (!await repository.verifier.verify(bytes, sig)) {
      return const ContentUpdateResult(
        ContentUpdateOutcome.rejected,
        'bad signature',
      );
    }
    final String json;
    final ContentBundle bundle;
    try {
      json = utf8.decode(bytes);
      bundle = readDownloadedContent(json);
    } on ContentRejected catch (e) {
      return ContentUpdateResult(ContentUpdateOutcome.rejected, e.reason);
    } on FormatException {
      return const ContentUpdateResult(
        ContentUpdateOutcome.rejected,
        'not UTF-8',
      );
    }
    final current = await repository.version();
    if (bundle.version <= current) {
      return ContentUpdateResult(
        ContentUpdateOutcome.rejected,
        'version ${bundle.version} is not newer than $current',
      );
    }
    await repository.adopt(bundle, json, sig);
    return ContentUpdateResult(
      ContentUpdateOutcome.updated,
      'version ${bundle.version}',
    );
  }

  Future<void> _checked(DateTime now) =>
      repository.cache.write(_Cache.checkedAt, now.toUtc().toIso8601String());

  Future<List<int>> _get(Uri u) async {
    final res = await client.get(u).timeout(timeout);
    if (res.statusCode != 200) throw StateError('HTTP ${res.statusCode}');
    if (res.bodyBytes.length > maxBytes) throw StateError('too large');
    return res.bodyBytes;
  }
}
