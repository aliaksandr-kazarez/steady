import 'dart:typed_data';

import 'bytes.dart';

/// Splits a logical message for the security characteristics into GATT
/// writes of `offset_LE2 || chunk`, 18 payload bytes per write.
List<Uint8List> fragmentWrite(List<int> message, {int chunkSize = 18}) => [
  for (var offset = 0; offset < message.length; offset += chunkSize)
    concat([
      u16leBytes(offset),
      message.sublist(
        offset,
        offset + chunkSize > message.length
            ? message.length
            : offset + chunkSize,
      ),
    ]),
];

/// Rebuilds a logical message from sensor notifications of
/// `sequence1 || chunk`. The sequence byte goes up by one per fragment.
final class NotificationAssembler {
  NotificationAssembler(this.expectedLength);

  /// Length of the logical message: 140 for the sensor certificate, 65 for
  /// its ephemeral key, 23 for the challenge, 67 for the Phase 6 response.
  final int expectedLength;
  final _buffer = BytesBuilder();
  int? _nextSequence;

  /// Adds one notification. Returns the whole message once it is complete,
  /// otherwise null. Throws [FormatException] on a sequence gap or overrun.
  Uint8List? add(List<int> notification) {
    if (notification.isEmpty) throw const FormatException('empty fragment');
    final sequence = notification[0];
    if (_nextSequence != null && sequence != _nextSequence) {
      throw FormatException(
        'fragment $sequence arrived, expected $_nextSequence',
      );
    }
    _nextSequence = (sequence + 1) & 0xff;
    _buffer.add(notification.sublist(1));
    if (_buffer.length > expectedLength) {
      throw FormatException(
        'message is ${_buffer.length} bytes, expected $expectedLength',
      );
    }
    return _buffer.length == expectedLength ? _buffer.takeBytes() : null;
  }
}
