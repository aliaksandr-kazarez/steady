import 'dart:convert';

/// How an Abbott app turns a LibreView account id into the 4-byte receiver
/// id a sensor is activated with. A sensor only accepts the id it was
/// started with, so taking over a sensor needs the fold of the app that
/// started it. An app that activates sensors itself can use any stable
/// 32-bit value instead.
enum ReceiverIdDerivation {
  /// The classic FreeStyle Libre 3 app.
  freeStyleLibre3,

  /// The US "Libre by Abbott" app up to 1.3.0.
  libreByAbbott,
}

/// The receiver id for [accountId] (the dashed UUID LibreView issues).
int receiverIdFor(String accountId, ReceiverIdDerivation derivation) {
  final bytes = ascii.encode(accountId.toLowerCase());
  var h = 0;
  switch (derivation) {
    case ReceiverIdDerivation.freeStyleLibre3:
      for (final b in bytes) {
        h = ((h * 0x811c9dc5) & 0xffffffff) ^ b;
      }
    case ReceiverIdDerivation.libreByAbbott:
      for (var i = 0; i + 4 <= bytes.length; i += 4) {
        final word =
            (bytes[i] << 24) |
            (bytes[i + 1] << 16) |
            (bytes[i + 2] << 8) |
            bytes[i + 3];
        h = (h + word) & 0xffffffff;
      }
  }
  return h;
}
