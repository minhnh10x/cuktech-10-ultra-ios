import Foundation
import Security

public struct SavedChargerProfile: Codable, Equatable, Sendable {
    public var name: String
    public var mac: String
    public var peripheralUUID: String
    public var model: String
    public var region: String

    public init(
        name: String = "CUKTECH 10 Ultra",
        mac: String = "",
        peripheralUUID: String = "",
        model: String = "njcuk.fitting.ad1204",
        region: String = "cn"
    ) {
        self.name = name
        self.mac = mac
        self.peripheralUUID = peripheralUUID
        self.model = model
        self.region = region
    }
}

/// Securely persists the 12-byte BLE Token in iOS Keychain and non-secret metadata in UserDefaults.
public final class ChargerStorage {
    public static let shared = ChargerStorage()

    private let serviceName = "com.cuktech.ultra.ios.keychain"
    private let tokenAccount = "ble_standard_auth_token"
    private let profileKey = "cuktech_saved_profile_v1"

    private init() {}

    // MARK: - Profile (UserDefaults)

    public func loadProfile() -> SavedChargerProfile {
        guard let data = UserDefaults.standard.data(forKey: profileKey),
              let profile = try? JSONDecoder().decode(SavedChargerProfile.self, from: data) else {
            return SavedChargerProfile()
        }
        return profile
    }

    public func saveProfile(_ profile: SavedChargerProfile) {
        if let data = try? JSONEncoder().encode(profile) {
            UserDefaults.standard.set(data, forKey: profileKey)
        }
    }

    public func clearProfile() {
        UserDefaults.standard.removeObject(forKey: profileKey)
    }

    // MARK: - 12-Byte BLE Token (iOS Keychain)

    public func loadBLEToken() -> String {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: tokenAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else {
            return ""
        }
        return String(decoding: data, as: UTF8.self)
    }

    @discardableResult
    public func saveBLEToken(_ token: String) -> Bool {
        let cleaned = token
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: " ", with: "")
            .lowercased()
        deleteBLEToken()
        guard !cleaned.isEmpty else { return true }

        let addQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: tokenAccount,
            kSecValueData as String: Data(cleaned.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock,
        ]
        return SecItemAdd(addQuery as CFDictionary, nil) == errSecSuccess
    }

    public func deleteBLEToken() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: tokenAccount,
        ]
        SecItemDelete(query as CFDictionary)
    }
}
