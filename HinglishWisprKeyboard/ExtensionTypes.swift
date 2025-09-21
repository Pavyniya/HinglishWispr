//
//  ExtensionTypes.swift
//  HinglishWisprKeyboard
//
//  Simplified types needed for the keyboard extension to compile independently
//

import Foundation

/// Supported languages for the keyboard extension
public enum SupportedLanguage: String, CaseIterable {
    case hindi = "hi"
    case punjabi = "pa"
    case gujarati = "gu"
    case marathi = "mr"
    case english = "en"
    
    var displayName: String {
        switch self {
        case .hindi: return "Hindi"
        case .punjabi: return "Punjabi"
        case .gujarati: return "Gujarati"
        case .marathi: return "Marathi"
        case .english: return "English"
        }
    }
}

/// Speech provider types for the keyboard extension
public enum SpeechProviderType: String, CaseIterable {
    case apple = "apple"
    case google = "google"
    case reverie = "reverie"
    
    var displayName: String {
        switch self {
        case .apple: return "Apple"
        case .google: return "Google"
        case .reverie: return "Reverie"
        }
    }
}