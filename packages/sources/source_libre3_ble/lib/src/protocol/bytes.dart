import 'dart:typed_data';

/// Little-endian unsigned 16-bit value at [offset].
int u16le(List<int> b, int offset) => b[offset] | (b[offset + 1] << 8);

/// Little-endian signed 16-bit value at [offset].
int i16le(List<int> b, int offset) => u16le(b, offset).toSigned(16);

Uint8List u16leBytes(int v) => Uint8List.fromList([v & 0xff, (v >> 8) & 0xff]);

Uint8List u32leBytes(int v) => Uint8List.fromList([
  v & 0xff,
  (v >> 8) & 0xff,
  (v >> 16) & 0xff,
  (v >> 24) & 0xff,
]);

Uint8List concat(Iterable<List<int>> parts) {
  final out = BytesBuilder(copy: false);
  for (final p in parts) {
    out.add(p);
  }
  return out.toBytes();
}

String hex(List<int> b) =>
    b.map((v) => v.toRadixString(16).padLeft(2, '0')).join();

Uint8List unhex(String s) {
  final clean = s.replaceAll(RegExp(r'\s'), '');
  return Uint8List.fromList([
    for (var i = 0; i < clean.length; i += 2)
      int.parse(clean.substring(i, i + 2), radix: 16),
  ]);
}
