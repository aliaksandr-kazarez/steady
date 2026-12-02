import 'dart:typed_data';

import 'package:meta/meta.dart';

import 'aes_ccm.dart';
import 'bytes.dart';

/// The three descriptor bytes that go into the CCM nonce of a data-plane
/// frame. Each channel has a preferred one.
enum PacketKind {
  kind0([0x00, 0x00, 0x00]),
  handshake([0x00, 0x00, 0x0f]),
  patchStatus([0x00, 0x00, 0xf0]),
  glucoseData([0x00, 0x0f, 0x00]),
  historicData([0x00, 0xf0, 0x00]),
  kind5([0x0f, 0x00, 0x00]),
  kind6([0xf0, 0x00, 0x00]),
  patchData([0x44, 0x00, 0x00]);

  const PacketKind(this.descriptor);

  final List<int> descriptor;
}

/// The session material the sensor hands over at the end of the handshake
/// (Phase 6). It is per connection and never leaves the device.
@immutable
final class Libre3SessionKeys {
  Libre3SessionKeys({required this.kEnc, required this.ivEnc}) {
    if (kEnc.length != 16) throw ArgumentError('kEnc must be 16 bytes');
    if (ivEnc.length != 8) throw ArgumentError('ivEnc must be 8 bytes');
  }

  final Uint8List kEnc;
  final Uint8List ivEnc;
}

/// Encrypts and decrypts data-plane frames:
/// `ciphertext || tag4 || sequence_LE2`, AES-CCM under `kEnc` with the nonce
/// `sequence_LE2 || descriptor3 || ivEnc8`.
final class DataPlaneCrypto {
  DataPlaneCrypto(this.keys);

  final Libre3SessionKeys keys;

  Uint8List _nonce(List<int> sequence, PacketKind kind) =>
      concat([sequence, kind.descriptor, keys.ivEnc]);

  /// The plaintext of [frame], or null when no descriptor verifies. The
  /// [preferred] descriptor is tried first, then every other known one.
  Uint8List? decrypt(List<int> frame, {required PacketKind preferred}) {
    if (frame.length < 6) return null;
    final sequence = frame.sublist(frame.length - 2);
    final body = Uint8List.fromList(frame.sublist(0, frame.length - 2));
    for (final kind in [
      preferred,
      ...PacketKind.values.where((k) => k != preferred),
    ]) {
      final plain = ccmDecrypt(
        key: keys.kEnc,
        nonce: _nonce(sequence, kind),
        ciphertextAndTag: body,
      );
      if (plain != null) return plain;
    }
    return null;
  }

  /// Builds a frame. Steady only needs this for tests and, later, for
  /// patch-control writes.
  Uint8List encrypt(
    List<int> plaintext, {
    required int sequence,
    required PacketKind kind,
  }) {
    final seq = u16leBytes(sequence);
    return concat([
      ccmEncrypt(
        key: keys.kEnc,
        nonce: _nonce(seq, kind),
        plaintext: Uint8List.fromList(plaintext),
      ),
      seq,
    ]);
  }
}
