import 'dart:typed_data';

import 'aes_ccm.dart';
import 'bytes.dart';
import 'data_plane.dart';

/// The sensor's authorization challenge: `R1_16 || nonce7`.
final class Libre3Challenge {
  Libre3Challenge.parse(List<int> bytes)
    : r1 = Uint8List.fromList(bytes.sublist(0, 16)),
      nonce = Uint8List.fromList(bytes.sublist(16, 23)) {
    if (bytes.length != 23) {
      throw const FormatException('challenge must be 23 bytes');
    }
  }

  final Uint8List r1;
  final Uint8List nonce;
}

/// The phone's answer (Phase 5): CCM of `R1 || R2 || blePin` under the
/// handshake key with the challenge nonce, zero-padded to 54 bytes.
///
/// [key] is the piece this package cannot produce yet: on a first pairing it
/// comes out of Abbott's obfuscated key derivation (see
/// the package README).
Uint8List buildPhase5({
  required Uint8List key,
  required Libre3Challenge challenge,
  required Uint8List r2,
  required Uint8List blePin,
}) {
  if (r2.length != 16) throw ArgumentError('R2 must be 16 bytes');
  if (blePin.length != 4) throw ArgumentError('BLE PIN must be 4 bytes');
  return concat([
    ccmEncrypt(
      key: key,
      nonce: challenge.nonce,
      plaintext: concat([challenge.r1, r2, blePin]),
    ),
    Uint8List(14),
  ]);
}

/// Reads the sensor's reply (Phase 6): `ciphertext56 || tag4 || nonce7`,
/// plaintext `R2 || R1 || kEnc16 || ivEnc8`. Returns null unless the tag
/// verifies and both random values are echoed.
Libre3SessionKeys? parsePhase6({
  required Uint8List key,
  required List<int> message,
  required Libre3Challenge challenge,
  required Uint8List r2,
}) {
  if (message.length != 67) return null;
  final plain = ccmDecrypt(
    key: key,
    nonce: Uint8List.fromList(message.sublist(60)),
    ciphertextAndTag: Uint8List.fromList(message.sublist(0, 60)),
  );
  if (plain == null) return null;
  if (hex(plain.sublist(0, 16)) != hex(r2)) return null;
  if (hex(plain.sublist(16, 32)) != hex(challenge.r1)) return null;
  return Libre3SessionKeys(
    kEnc: plain.sublist(32, 48),
    ivEnc: plain.sublist(48, 56),
  );
}
