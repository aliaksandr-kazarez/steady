import 'dart:convert';
import 'dart:typed_data';

import 'package:meta/meta.dart';
import 'package:pointycastle/export.dart';

import 'bytes.dart';
import 'p256.dart';

/// The public keys Abbott signs sensor certificates with. Verifier
/// material only; there is nothing secret in them.
const libre3PatchSigningKeys = <String>[
  '04b69d1734f5e425bcc0576ad1f727c1311c90b6ea986f006e7e9f9096f6a8284f'
      '12bf7ddfe154a3f1d45a0f2734ecabca6b9eb56ee4ecca87853ad853b6a64180',
  '04a2d8478990945f70a9570ade07b155bc904d2d380647587b12391701309bd10b'
      '5990c4c47c47f1f08046cb6f2de0748d1fa7f73790ec9d8dd637212778528838',
];

/// The identity a phone app presents to the sensor: a 162-byte certificate
/// and the private key behind the public key inside it.
///
/// This package ships none. Whoever builds the app supplies it at run time;
/// see `Libre3CredentialSource`.
@immutable
final class Libre3AppCredential {
  /// Throws [FormatException] unless [certificate] is 162 bytes and its
  /// public key belongs to [privateKey].
  Libre3AppCredential({
    required this.label,
    required this.privateKey,
    required this.certificate,
  }) {
    if (certificate.length != 162 || certificate[33] != 0x04) {
      throw const FormatException('app certificate must be 162 bytes');
    }
    if (hex(P256.publicKey(privateKey)) != hex(publicKey)) {
      throw FormatException('credential "$label": key and certificate differ');
    }
  }

  /// Parses `{ "format": 1, "curve": "P-256", "identities": [ { "label",
  /// "privateKeyHex", "certificateHex" } ] }`.
  static List<Libre3AppCredential> listFromJson(String json) {
    final Object? root = jsonDecode(json);
    if (root is! Map<String, Object?> ||
        root['format'] != 1 ||
        root['curve'] != 'P-256' ||
        root['identities'] is! List<Object?>) {
      throw const FormatException('not an app-credential file');
    }
    return [
      for (final item in root['identities']! as List<Object?>)
        if (item case {
          'label': final String label,
          'privateKeyHex': final String key,
          'certificateHex': final String certificate,
        })
          Libre3AppCredential(
            label: label,
            privateKey: unhex(key),
            certificate: unhex(certificate),
          )
        else
          throw const FormatException('malformed app credential'),
    ];
  }

  /// Stored with a pairing, so a reconnect uses the same credential.
  final String label;
  final Uint8List privateKey;
  final Uint8List certificate;

  Uint8List get publicKey => certificate.sublist(33, 98);

  /// The key for the Phase 5 and Phase 6 messages:
  /// `SHA-256(00 00 00 01 || Ze || Zs)[0..16]`, with `Ze` from the two
  /// ephemeral keys and `Zs` from the two static keys.
  Uint8List authKey({
    required Uint8List phoneEphemeralPrivate,
    required Uint8List sensorEphemeralPublic,
    required Uint8List sensorStaticPublic,
  }) {
    final ze = P256.sharedSecret(phoneEphemeralPrivate, sensorEphemeralPublic);
    final zs = P256.sharedSecret(privateKey, sensorStaticPublic);
    return SHA256Digest()
        .process(
          concat([
            [0, 0, 0, 1],
            ze,
            zs,
          ]),
        )
        .sublist(0, 16);
  }
}

/// The 140-byte certificate a sensor presents:
/// `header11 || staticPublicKey65 || signature64`.
@immutable
final class Libre3SensorCertificate {
  Libre3SensorCertificate.parse(List<int> bytes)
    : raw = Uint8List.fromList(bytes) {
    if (raw.length != 140 || raw[11] != 0x04) {
      throw const FormatException('not a Libre 3 sensor certificate');
    }
  }

  final Uint8List raw;

  Uint8List get staticPublicKey => raw.sublist(11, 76);

  /// Whether one of [signingKeys] (65-byte points) signed this certificate.
  bool isSignedByAny(Iterable<Uint8List> signingKeys) => signingKeys.any(
    (key) => P256.verify(
      publicKey: key,
      message: raw.sublist(0, 76),
      signature: raw.sublist(76),
    ),
  );
}
