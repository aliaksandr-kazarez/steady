import 'dart:typed_data';

import 'package:pointycastle/export.dart';

/// AES-CCM (NIST SP 800-38C) in pure Dart. Libre 3 uses it with a 4-byte tag
/// for both the handshake messages and every data-plane frame.
///
/// Returns `ciphertext || tag`.
Uint8List ccmEncrypt({
  required Uint8List key,
  required Uint8List nonce,
  required Uint8List plaintext,
  int tagLength = 4,
  Uint8List? associatedData,
}) => _ccm(true, key, nonce, plaintext, tagLength, associatedData);

/// Decrypts `ciphertext || tag`. Returns null when the tag does not verify,
/// so callers can try another nonce without exceptions.
Uint8List? ccmDecrypt({
  required Uint8List key,
  required Uint8List nonce,
  required Uint8List ciphertextAndTag,
  int tagLength = 4,
  Uint8List? associatedData,
}) {
  if (ciphertextAndTag.length < tagLength) return null;
  try {
    return _ccm(false, key, nonce, ciphertextAndTag, tagLength, associatedData);
  } on InvalidCipherTextException {
    return null;
  } on StateError {
    // pointycastle reports a failed tag as a StateError.
    return null;
  }
}

Uint8List _ccm(
  bool encrypt,
  Uint8List key,
  Uint8List nonce,
  Uint8List input,
  int tagLength,
  Uint8List? aad,
) {
  final cipher = CCMBlockCipher(AESEngine())
    ..init(
      encrypt,
      AEADParameters(
        KeyParameter(key),
        tagLength * 8,
        nonce,
        aad ?? Uint8List(0),
      ),
    );
  return cipher.process(input);
}
