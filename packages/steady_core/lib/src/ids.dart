import 'dart:math';

/// Creates ids for new log entries. Injected so tests get predictable ids.
typedef IdGenerator = String Function();

final _random = Random.secure();

/// A random 128-bit id as 32 hex characters.
String randomId() {
  final out = StringBuffer();
  for (var i = 0; i < 16; i++) {
    out.write(_random.nextInt(256).toRadixString(16).padLeft(2, '0'));
  }
  return out.toString();
}
