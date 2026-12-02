import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

/// The P-256 operations the Libre 3 handshake needs, on the wire formats it
/// uses: 32-byte big-endian scalars, 65-byte uncompressed points
/// (`04 || X || Y`) and 64-byte raw `r || s` signatures.
abstract final class P256 {
  static final _params = ECCurve_secp256r1();
  static final _p = BigInt.parse(
    'ffffffff00000001000000000000000000000000ffffffffffffffffffffffff',
    radix: 16,
  );

  /// A new private scalar in `[1, n-1]`.
  static Uint8List newPrivateKey(Random random) {
    while (true) {
      final candidate = _toInt(
        Uint8List.fromList(List.generate(32, (_) => random.nextInt(256))),
      );
      if (candidate > BigInt.zero && candidate < _params.n) {
        return _toBytes(candidate);
      }
    }
  }

  /// The public point of [privateKey].
  static Uint8List publicKey(Uint8List privateKey) =>
      (_params.G * _scalar(privateKey))!.getEncoded(false);

  /// The ECDH shared secret: the X coordinate of `privateKey * peer`.
  /// Throws [FormatException] when [peerPublicKey] is not a point on P-256.
  static Uint8List sharedSecret(Uint8List privateKey, Uint8List peerPublicKey) {
    final shared = (_point(peerPublicKey) * _scalar(privateKey))!;
    if (shared.isInfinity) throw const FormatException('degenerate ECDH');
    return _toBytes(shared.x!.toBigInteger()!);
  }

  /// Whether [signature] (`r || s`) is a valid ECDSA-SHA-256 signature of
  /// [message] under [publicKey]. Malformed input is simply not valid.
  static bool verify({
    required Uint8List publicKey,
    required Uint8List message,
    required Uint8List signature,
  }) {
    if (signature.length != 64) return false;
    try {
      final signer = ECDSASigner(SHA256Digest())
        ..init(
          false,
          PublicKeyParameter<ECPublicKey>(
            ECPublicKey(_point(publicKey), _params),
          ),
        );
      return signer.verifySignature(
        message,
        ECSignature(
          _toInt(signature.sublist(0, 32)),
          _toInt(signature.sublist(32)),
        ),
      );
    } on FormatException {
      return false;
    }
  }

  static BigInt _scalar(Uint8List bytes) {
    final d = _toInt(bytes);
    if (bytes.length != 32 || d <= BigInt.zero || d >= _params.n) {
      throw const FormatException('not a P-256 private key');
    }
    return d;
  }

  /// Decodes an uncompressed point and checks it is on the curve, so a
  /// hostile peer cannot steer the shared secret with an invalid point.
  static ECPoint _point(Uint8List encoded) {
    if (encoded.length != 65 || encoded[0] != 0x04) {
      throw const FormatException('not an uncompressed P-256 point');
    }
    final x = _toInt(encoded.sublist(1, 33)), y = _toInt(encoded.sublist(33));
    final a = _params.curve.a!.toBigInteger()!;
    final b = _params.curve.b!.toBigInteger()!;
    if (x >= _p ||
        y >= _p ||
        (y * y - (x * x * x + a * x + b)) % _p != BigInt.zero) {
      throw const FormatException('point is not on P-256');
    }
    return _params.curve.createPoint(x, y);
  }

  static BigInt _toInt(Uint8List bytes) {
    var v = BigInt.zero;
    for (final b in bytes) {
      v = (v << 8) | BigInt.from(b);
    }
    return v;
  }

  static Uint8List _toBytes(BigInt v) {
    final out = Uint8List(32);
    for (var i = 31; i >= 0; i--) {
      out[i] = (v & BigInt.from(0xff)).toInt();
      v >>= 8;
    }
    return out;
  }
}
