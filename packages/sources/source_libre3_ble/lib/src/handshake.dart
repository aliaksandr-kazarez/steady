import 'dart:async';
import 'dart:collection';
import 'dart:math';
import 'dart:typed_data';

import 'package:steady_core/steady_core.dart';

import 'ports.dart';
import 'protocol/bytes.dart';
import 'protocol/certificates.dart';
import 'protocol/data_plane.dart';
import 'protocol/fragments.dart';
import 'protocol/handshake_messages.dart';
import 'protocol/p256.dart';

/// The Libre 3 security handshake.
///
/// A sensor that was paired before is first asked for the short reconnect
/// (challenge and reply under the saved key). Otherwise, or when that is
/// refused, the full exchange runs: certificates, ephemeral keys, then
/// challenge and reply. Every failure is a `SourceException(authFailed)`.
final class Libre3Handshake implements Libre3Authorizer {
  Libre3Handshake({
    required this._credentials,
    Random? random,
    Iterable<Uint8List>? sensorSigningKeys,
    this.stepTimeout = const Duration(seconds: 5),
    void Function(String message)? log,
  }) : _random = random ?? Random.secure(),
       _signingKeys =
           sensorSigningKeys?.toList() ??
           libre3PatchSigningKeys.map(unhex).toList(),
       _log = log ?? ((_) {});

  final Libre3CredentialSource _credentials;
  final Random _random;
  final List<Uint8List> _signingKeys;
  final void Function(String) _log;

  /// How long to wait for each answer from the sensor.
  final Duration stepTimeout;

  @override
  Future<Libre3Authorization> authorize(
    Libre3BleTransport transport,
    Libre3Pairing pairing,
  ) async {
    final savedKey = pairing.authKey;
    if (savedKey != null) {
      try {
        return await _attempt(transport, (link) async {
          final keys = await _challenge(link, savedKey, pairing.blePin);
          return Libre3Authorization(keys: keys);
        });
      } on SourceException catch (e) {
        _log('short reconnect refused (${e.message}); pairing in full');
        await _reconnect(transport, pairing);
      }
    }

    final credentials = _ordered(await _credentials.load(), pairing);
    if (credentials.isEmpty) {
      throw const SourceException(
        SourceErrorKind.authFailed,
        'No app credential is available',
      );
    }
    SourceException? last;
    for (final credential in credentials) {
      if (last != null) await _reconnect(transport, pairing);
      try {
        return await _attempt(
          transport,
          (link) => _full(link, credential, pairing.blePin),
        );
      } on SourceException catch (e) {
        _log('credential "${credential.label}" not accepted: ${e.message}');
        last = e;
      }
    }
    throw last!;
  }

  /// The credential the sensor was paired with goes first.
  List<Libre3AppCredential> _ordered(
    List<Libre3AppCredential> all,
    Libre3Pairing pairing,
  ) => [
    ...all.where((c) => c.label == pairing.credentialLabel),
    ...all.where((c) => c.label != pairing.credentialLabel),
  ];

  /// A sensor that refused a handshake does not accept another one on the
  /// same connection.
  Future<void> _reconnect(
    Libre3BleTransport transport,
    Libre3Pairing pairing,
  ) async {
    await transport.disconnect();
    await transport.connect(pairing.bleAddress);
  }

  Future<Libre3Authorization> _attempt(
    Libre3BleTransport transport,
    Future<Libre3Authorization> Function(_SecurityLink link) run,
  ) async {
    final link = _SecurityLink(transport, stepTimeout);
    try {
      return await run(link);
    } on FormatException catch (e) {
      throw SourceException(SourceErrorKind.authFailed, e.message);
    } finally {
      await link.close();
    }
  }

  Future<Libre3Authorization> _full(
    _SecurityLink link,
    Libre3AppCredential credential,
    Uint8List blePin,
  ) async {
    await link.command(_Command.startAuthentication);
    await link.command(_Command.loadCertificate);
    await link.send(Libre3Characteristic.secCertData, credential.certificate);
    await link.command(_Command.certificateLoadDone, expect: 0x04);

    await link.command(_Command.getCertificate, expect: 0x0a);
    final certificate = Libre3SensorCertificate.parse(
      await link.receive(Libre3Characteristic.secCertData, 140),
    );
    if (!certificate.isSignedByAny(_signingKeys)) {
      throw const SourceException(
        SourceErrorKind.authFailed,
        'The sensor certificate is not signed by a known key',
      );
    }

    await link.command(_Command.validateCertificate);
    final ephemeral = P256.newPrivateKey(_random);
    await link.send(
      Libre3Characteristic.secCertData,
      concat([P256.publicKey(ephemeral), Uint8List(7)]),
    );
    await link.command(_Command.ephemeralDone, expect: 0x0f);
    final sensorEphemeral = await link.receive(
      Libre3Characteristic.secCertData,
      65,
    );

    final authKey = credential.authKey(
      phoneEphemeralPrivate: ephemeral,
      sensorEphemeralPublic: sensorEphemeral,
      sensorStaticPublic: certificate.staticPublicKey,
    );
    final keys = await _challenge(link, authKey, blePin);
    return Libre3Authorization(
      keys: keys,
      authKey: authKey,
      credentialLabel: credential.label,
    );
  }

  /// Phase 5 and 6: prove the key to the sensor and receive session keys.
  Future<Libre3SessionKeys> _challenge(
    _SecurityLink link,
    Uint8List authKey,
    Uint8List blePin,
  ) async {
    await link.command(_Command.startAuthorization, expect: 0x08);
    final challenge = Libre3Challenge.parse(
      await link.receive(Libre3Characteristic.secChallengeData, 23),
    );
    final r2 = Uint8List.fromList(
      List.generate(16, (_) => _random.nextInt(256)),
    );
    await link.send(
      Libre3Characteristic.secChallengeData,
      buildPhase5(key: authKey, challenge: challenge, r2: r2, blePin: blePin),
    );
    await link.command(_Command.challengeLoadDone, expect: 0x08);
    final keys = parsePhase6(
      key: authKey,
      message: await link.receive(Libre3Characteristic.secChallengeData, 67),
      challenge: challenge,
      r2: r2,
    );
    if (keys == null) {
      throw const SourceException(
        SourceErrorKind.authFailed,
        'The sensor reply did not verify',
      );
    }
    return keys;
  }
}

abstract final class _Command {
  static const startAuthentication = 0x01;
  static const loadCertificate = 0x02;
  static const certificateLoadDone = 0x03;
  static const challengeLoadDone = 0x08;
  static const getCertificate = 0x09;
  static const validateCertificate = 0x0d;
  static const ephemeralDone = 0x0e;
  static const startAuthorization = 0x11;
}

/// The three security characteristics, with every notification queued from
/// the start so an answer that arrives before it is awaited is not lost.
final class _SecurityLink {
  _SecurityLink(this._transport, this._timeout) {
    for (final c in const [
      Libre3Characteristic.secCommandResponse,
      Libre3Characteristic.secCertData,
      Libre3Characteristic.secChallengeData,
    ]) {
      _queues[c] = _NotificationQueue(_transport.notifications(c));
    }
  }

  final Libre3BleTransport _transport;
  final Duration _timeout;
  final _queues = <Libre3Characteristic, _NotificationQueue>{};

  /// Writes a one-byte command and, when [expect] is given, waits for a
  /// response that starts with it.
  Future<void> command(int code, {int? expect}) async {
    await _transport.write(
      Libre3Characteristic.secCommandResponse,
      Uint8List.fromList([code]),
    );
    if (expect == null) return;
    final response = await _next(Libre3Characteristic.secCommandResponse);
    if (response.isEmpty || response[0] != expect) {
      throw SourceException(
        SourceErrorKind.authFailed,
        'Command 0x${code.toRadixString(16)} answered ${hex(response)}',
      );
    }
  }

  Future<void> send(Libre3Characteristic c, List<int> message) async {
    for (final fragment in fragmentWrite(message)) {
      await _transport.write(c, fragment);
    }
  }

  Future<Uint8List> receive(Libre3Characteristic c, int length) async {
    final assembler = NotificationAssembler(length);
    while (true) {
      final message = assembler.add(await _next(c));
      if (message != null) return message;
    }
  }

  Future<Uint8List> _next(Libre3Characteristic c) => _queues[c]!.next().timeout(
    _timeout,
    onTimeout: () => throw SourceException(
      SourceErrorKind.authFailed,
      'The sensor did not answer on ${c.name}',
    ),
  );

  Future<void> close() async {
    for (final q in _queues.values) {
      await q.close();
    }
  }
}

final class _NotificationQueue {
  _NotificationQueue(Stream<Uint8List> stream) {
    _subscription = stream.listen((value) {
      final waiter = _waiter;
      if (waiter != null) {
        _waiter = null;
        waiter.complete(value);
      } else {
        _pending.add(value);
      }
    });
  }

  late final StreamSubscription<Uint8List> _subscription;
  final _pending = Queue<Uint8List>();
  Completer<Uint8List>? _waiter;

  Future<Uint8List> next() {
    if (_pending.isNotEmpty) return Future.value(_pending.removeFirst());
    return (_waiter = Completer<Uint8List>()).future;
  }

  Future<void> close() => _subscription.cancel();
}
