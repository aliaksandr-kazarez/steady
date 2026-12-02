import Foundation
import Security

/// Where the app leaves the widgets' snapshot: one item in a keychain
/// access group that the app and the SteadyWidgets extension share
/// (`keychain-access-groups` in both entitlements files). A keychain group
/// needs no setup in the developer portal, unlike an App Group: it is
/// allowed by the team prefix every App Store profile carries.
///
/// The item stays readable after the first unlock, so Lock Screen widgets
/// work while the phone is locked.
enum SharedGlanceStore {
  static let groupSuffix = "io.github.aliaksandrkazarez.steady.shared"
  static let service = "io.github.aliaksandrkazarez.steady.glance"
  static let account = "glance"

  /// "TEAMID.io.github.aliaksandrkazarez.steady.shared", or nil when the
  /// team prefix can't be found (an unsigned or simulator build).
  static var accessGroup: String? {
    guard let prefix = teamPrefix() else { return nil }
    return "\(prefix).\(groupSuffix)"
  }

  /// Saves [json]; throws the keychain status on failure.
  static func write(_ json: String) throws {
    guard let group = accessGroup else { throw StoreError.noTeamPrefix }
    let base: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: account,
      kSecAttrAccessGroup as String: group,
    ]
    let data = Data(json.utf8)
    let update: [String: Any] = [
      kSecValueData as String: data,
      kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock,
    ]
    var status = SecItemUpdate(base as CFDictionary, update as CFDictionary)
    if status == errSecItemNotFound {
      status = SecItemAdd(base.merging(update) { $1 } as CFDictionary, nil)
    }
    guard status == errSecSuccess else { throw StoreError.keychain(status) }
  }

  static func read() -> String? {
    guard let group = accessGroup else { return nil }
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: account,
      kSecAttrAccessGroup as String: group,
      kSecReturnData as String: true,
      kSecMatchLimit as String: kSecMatchLimitOne,
    ]
    var out: CFTypeRef?
    guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess,
      let data = out as? Data
    else { return nil }
    return String(data: data, encoding: .utf8)
  }

  enum StoreError: Error, CustomStringConvertible {
    case noTeamPrefix
    case keychain(OSStatus)

    var description: String {
      switch self {
      case .noTeamPrefix: return "no team prefix (unsigned build?)"
      case .keychain(errSecMissingEntitlement):
        return "keychain status \(errSecMissingEntitlement): the shared keychain group is not in this build's signed entitlements"
      case .keychain(let s): return "keychain status \(s)"
      }
    }
  }

  private static var cachedPrefix: String?

  /// The team prefix, read from the default access group of a small item
  /// this target keeps in its own keychain group.
  private static func teamPrefix() -> String? {
    if let p = cachedPrefix { return p }
    let probe: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: "\(service).prefix",
      kSecAttrAccount as String: "prefix",
      kSecReturnAttributes as String: true,
      kSecMatchLimit as String: kSecMatchLimitOne,
    ]
    var out: CFTypeRef?
    var status = SecItemCopyMatching(probe as CFDictionary, &out)
    if status == errSecItemNotFound {
      var add = probe
      add.removeValue(forKey: kSecMatchLimit as String)
      add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
      status = SecItemAdd(add as CFDictionary, &out)
    }
    guard status == errSecSuccess,
      let attrs = out as? [String: Any],
      let group = attrs[kSecAttrAccessGroup as String] as? String,
      let prefix = group.split(separator: ".").first
    else { return nil }
    cachedPrefix = String(prefix)
    return cachedPrefix
  }
}
