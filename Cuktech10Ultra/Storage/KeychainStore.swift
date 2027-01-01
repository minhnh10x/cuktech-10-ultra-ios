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
    private let fallbackTokenKey = "cuktech_ble_token_fallback_v1"
    private let profileKey = "cuktech_saved_profile_v1"
    private let appLanguageKey = "cuktech_app_language_v1"
    private let appAppearanceKey = "cuktech_app_appearance_v1"
    private let appUIStyleKey = "cuktech_app_ui_style_v1"
    private let autoConnectKey = "cuktech_auto_connect_on_launch_v1"

    private init() {}

    // MARK: - App Preferences

    public func loadAppLanguage() -> AppLanguage {
        if let raw = UserDefaults.standard.string(forKey: appLanguageKey),
           let lang = AppLanguage(rawValue: raw) {
            return lang
        }
        return .systemDefault
    }

    public func saveAppLanguage(_ language: AppLanguage) {
        UserDefaults.standard.set(language.rawValue, forKey: appLanguageKey)
    }

    public func loadAppAppearance() -> AppAppearance {
        if let raw = UserDefaults.standard.string(forKey: appAppearanceKey),
           let appearance = AppAppearance(rawValue: raw) {
            return appearance
        }
        return .system
    }

    public func saveAppAppearance(_ appearance: AppAppearance) {
        UserDefaults.standard.set(appearance.rawValue, forKey: appAppearanceKey)
    }

    public func loadAppUIStyle() -> AppUIStyle {
        if let raw = UserDefaults.standard.string(forKey: appUIStyleKey),
           let style = AppUIStyle(rawValue: raw) {
            return style
        }
        return .liquidGlass
    }

    public func saveAppUIStyle(_ style: AppUIStyle) {
        UserDefaults.standard.set(style.rawValue, forKey: appUIStyleKey)
    }

    public func loadAutoConnectOnLaunch() -> Bool {
        UserDefaults.standard.bool(forKey: autoConnectKey)
    }

    public func saveAutoConnectOnLaunch(_ enabled: Bool) {
        UserDefaults.standard.set(enabled, forKey: autoConnectKey)
    }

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

    // MARK: - 12-Byte BLE Token (iOS Keychain with sideload fallback)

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
        if status == errSecSuccess, let data = result as? Data {
            let value = String(decoding: data, as: UTF8.self)
            if !value.isEmpty { return value }
        }
        return UserDefaults.standard.string(forKey: fallbackTokenKey) ?? ""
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
        let ok = SecItemAdd(addQuery as CFDictionary, nil) == errSecSuccess
        if !ok {
            // Some sideloading re-signers strip keychain-access-groups; persist locally so token isn't lost
            UserDefaults.standard.set(cleaned, forKey: fallbackTokenKey)
        }
        return true
    }

    public func deleteBLEToken() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: tokenAccount,
        ]
        SecItemDelete(query as CFDictionary)
        UserDefaults.standard.removeObject(forKey: fallbackTokenKey)
    }
}
