import Foundation
import SwiftUI

public enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case vietnamese = "vi"
    case english = "en"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .vietnamese: return "Tiếng Việt"
        case .english: return "English"
        }
    }

    public static var systemDefault: AppLanguage {
        let preferred = Locale.preferredLanguages.first?.lowercased() ?? ""
        return preferred.hasPrefix("en") ? .english : .vietnamese
    }

    public func text(_ vi: String, en: String) -> String {
        self == .english ? en : vi
    }
}

private struct AppLanguageEnvironmentKey: EnvironmentKey {
    static let defaultValue: AppLanguage = .vietnamese
}

public extension EnvironmentValues {
    var appLanguage: AppLanguage {
        get { self[AppLanguageEnvironmentKey.self] }
        set { self[AppLanguageEnvironmentKey.self] = newValue }
    }
}

public enum AppAppearance: String, CaseIterable, Identifiable, Sendable {
    case system = "system"
    case light = "light"
    case dark = "dark"

    public var id: String { rawValue }

    public var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    public func title(in language: AppLanguage) -> String {
        switch self {
        case .system: return language.text("Theo thiết bị", en: "System")
        case .light: return language.text("Sáng", en: "Light")
        case .dark: return language.text("Tối", en: "Dark")
        }
    }

    public var symbolName: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max.fill"
        case .dark: return "moon.fill"
        }
    }
}

public enum AppUIStyle: String, CaseIterable, Identifiable, Sendable {
    case liquidGlass = "liquid_glass"
    case materialFlat = "material_flat"

    public var id: String { rawValue }

    public func title(in language: AppLanguage) -> String {
        switch self {
        case .liquidGlass: return "Liquid Glass"
        case .materialFlat: return language.text("Phẳng (M3)", en: "Flat (M3)")
        }
    }

    public var symbolName: String {
        switch self {
        case .liquidGlass: return "sparkles"
        case .materialFlat: return "rectangle.3.group.fill"
        }
    }
}

private struct AppUIStyleEnvironmentKey: EnvironmentKey {
    static let defaultValue: AppUIStyle = .liquidGlass
}

public extension EnvironmentValues {
    var appUIStyle: AppUIStyle {
        get { self[AppUIStyleEnvironmentKey.self] }
        set { self[AppUIStyleEnvironmentKey.self] = newValue }
    }
}
