//
//  ExtensionShared.swift
//  HinglishWisprKeyboard (scaffold)
//
//  This file contains shared keys and convenience accessors for App Group
//  preferences that both the host app and the keyboard extension can use.
//

import Foundation

public enum AppGroupConfig {
    /// Replace this with your real App Group identifier and enable it on both
    /// the app target and the keyboard extension target in Signing & Capabilities.
    public static var appGroupId: String {
        // Attempt to read from main app Config.plist export if available
        if let id = Bundle.main.object(forInfoDictionaryKey: "AppGroupIdentifier") as? String, !id.isEmpty {
            return id
        }
        // Fallback placeholder
        return "group.com.example.hinglishwispr"
    }

    public static var groupDefaults: UserDefaults? {
        return UserDefaults(suiteName: appGroupId)
    }
}

public enum SharedKeys {
    public static let language = "HW_Shared_Language"
    public static let provider = "HW_Shared_Provider"
    public static let romanize = "HW_Shared_Romanize"
}

public struct SharedPreferences {
    public static func setLanguage(_ raw: String) {
        AppGroupConfig.groupDefaults?.set(raw, forKey: SharedKeys.language)
    }
    public static func language() -> String? {
        AppGroupConfig.groupDefaults?.string(forKey: SharedKeys.language)
    }

    public static func setProvider(_ raw: String) {
        AppGroupConfig.groupDefaults?.set(raw, forKey: SharedKeys.provider)
    }
    public static func provider() -> String? {
        AppGroupConfig.groupDefaults?.string(forKey: SharedKeys.provider)
    }

    public static func setRomanize(_ on: Bool) {
        AppGroupConfig.groupDefaults?.set(on, forKey: SharedKeys.romanize)
    }
    public static func romanize() -> Bool {
        AppGroupConfig.groupDefaults?.bool(forKey: SharedKeys.romanize) ?? true
    }
}
