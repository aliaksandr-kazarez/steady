import 'dart:convert';
import 'dart:typed_data';

import 'package:meta/meta.dart';

import 'bytes.dart';

/// NFC command codes (ISO 15693 custom commands, manufacturer code 0x7a).
abstract final class Libre3NfcCommand {
  static const patchInfo = 0xa1;

  /// Starts a new sensor. Cannot be undone: it starts the wear period.
  static const activate = 0xa0;

  /// Moves an active sensor to this receiver. The previous app loses it.
  static const switchReceiver = 0xa8;
}

/// The checksum on NFC command bodies: CRC-16 with polynomial 0x1021 and
/// initial value 0xffff, each input byte bit-reversed first.
///
/// Written from the protocol notes. No published test vector exists, so it
/// is not yet confirmed against a sensor.
int abbottCrc16(List<int> data) {
  var crc = 0xffff;
  for (final byte in data) {
    var reversed = 0;
    for (var bit = 0; bit < 8; bit++) {
      if (byte & (1 << bit) != 0) reversed |= 0x80 >> bit;
    }
    crc ^= reversed << 8;
    for (var i = 0; i < 8; i++) {
      crc = (crc & 0x8000) != 0 ? ((crc << 1) ^ 0x1021) : (crc << 1);
      crc &= 0xffff;
    }
  }
  return crc;
}

/// The 10-byte body of the activate and switch-receiver commands:
/// `timeSeconds_LE4 || receiverId_LE4 || crc16_LE2`.
Uint8List activationBody({required DateTime time, required int receiverId}) {
  final head = concat([
    u32leBytes(time.toUtc().millisecondsSinceEpoch ~/ 1000),
    u32leBytes(receiverId),
  ]);
  return concat([head, u16leBytes(abbottCrc16(head))]);
}

/// What the patch-info read (0xa1) says about a sensor.
@immutable
final class Libre3PatchInfo {
  const Libre3PatchInfo({
    required this.lifeCountMinutes,
    required this.firmware,
    required this.state,
    required this.serial,
  });

  /// Parses the normalized response, which starts `00 a5`.
  factory Libre3PatchInfo.parse(List<int> r) {
    if (r.length < 27 || r[0] != 0x00 || r[1] != 0xa5) {
      throw const FormatException('not a Libre 3 patch-info response');
    }
    return Libre3PatchInfo(
      lifeCountMinutes: u16le(r, 9),
      firmware: r.sublist(13, 17).join('.'),
      state: r[17],
      serial: ascii.decode(r.sublist(18, 27)),
    );
  }

  final int lifeCountMinutes;
  final String firmware;

  /// 0x01 is a sensor that has not been started.
  final int state;
  final String serial;

  bool get isNew => state == 0x01;
}

/// What an activate or switch-receiver command returns: where to connect
/// over Bluetooth, and the PIN that closes the handshake.
@immutable
final class Libre3ActivationResponse {
  const Libre3ActivationResponse({
    required this.bleAddress,
    required this.blePin,
  });

  /// Parses `00 a5 00 || bleAddress_LE6 || blePin4 || time4 || crc2`.
  factory Libre3ActivationResponse.parse(List<int> r) {
    if (r.length != 19 || r[0] != 0x00 || r[1] != 0xa5) {
      throw const FormatException('not a Libre 3 activation response');
    }
    return Libre3ActivationResponse(
      bleAddress: r
          .sublist(3, 9)
          .reversed
          .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
          .join(':'),
      blePin: Uint8List.fromList(r.sublist(9, 13)),
    );
  }

  /// For example `E4:2A:11:22:33:44`.
  final String bleAddress;
  final Uint8List blePin;
}
