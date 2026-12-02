import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:steady_core/steady_core.dart';

/// [SecretStore] in the iOS Keychain or the Android Keystore, for the
/// LibreLinkUp sign-in. Values stay on this device: the Keychain item is
/// not synced to iCloud, and Android backups leave the store out (see the
/// backup rules).
final class SecureSecretStore implements SecretStore {
  SecureSecretStore([FlutterSecureStorage? storage])
    : _storage =
          storage ??
          const FlutterSecureStorage(
            iOptions: IOSOptions(
              // Readable after the first unlock, so a refresh while the
              // phone is locked can still sign in.
              accessibility: KeychainAccessibility.first_unlock_this_device,
            ),
          );

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}
