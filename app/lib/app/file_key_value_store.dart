import 'dart:convert';
import 'dart:io';

import 'package:steady_core/steady_core.dart';

/// A small JSON file of string values, for flags that must survive a
/// restart but are not secret, such as "Apple Health setup finished".
/// Real secrets (LibreLinkUp token, Bluetooth keys) need a Keychain or
/// Keystore implementation of [SecretStore] instead.
final class FileKeyValueStore implements SecretStore {
  FileKeyValueStore(this.file);

  final File file;
  Map<String, String>? _cache;

  Future<Map<String, String>> _values() async {
    if (_cache != null) return _cache!;
    try {
      final decoded = jsonDecode(await file.readAsString()) as Map;
      _cache = {for (final e in decoded.entries) '${e.key}': '${e.value}'};
    } on Object {
      _cache = {};
    }
    return _cache!;
  }

  Future<void> _save(Map<String, String> values) async {
    await file.parent.create(recursive: true);
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonEncode(values), flush: true);
    await tmp.rename(file.path);
  }

  @override
  Future<String?> read(String key) async => (await _values())[key];

  @override
  Future<void> write(String key, String value) async {
    final values = await _values();
    values[key] = value;
    await _save(values);
  }

  @override
  Future<void> delete(String key) async {
    final values = await _values();
    if (values.remove(key) != null) await _save(values);
  }
}
