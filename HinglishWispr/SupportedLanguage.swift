//
//  SupportedLanguage.swift
//  HinglishWispr
//
//  Created on 19/09/2025
//  Real-time voice dictation for Hindi, Hinglish, and Punjabi speech
//

import Foundation

/// Enumeration of supported languages for speech recognition
enum SupportedLanguage: String, CaseIterable, Identifiable, Codable {
    case english = "en"
    case hindi = "hi"
    case punjabi = "pa"
    case hinglish = "hi-Latn"
    case gujarati = "gu"  // Additional Indian language support
    case marathi = "mr"   // Additional Indian language support
    
    var id: String { rawValue }
    
    /// Display name for the language in the UI
    var displayName: String {
        switch self {
        case .english: return "English (India)"
        case .hindi: return "हिंदी (Hindi)"
        case .punjabi: return "ਪੰਜਾਬੀ (Punjabi)"
        case .hinglish: return "Hinglish (हिंग्लिश)"
        case .gujarati: return "ગુજરાતી (Gujarati)"
        case .marathi: return "मराठी (Marathi)"
        }
    }
    
    /// Short display name for compact UI elements
    var shortName: String {
        switch self {
        case .english: return "EN"
        case .hindi: return "हि"
        case .punjabi: return "ਪੰ"
        case .hinglish: return "Hi-En"
        case .gujarati: return "ગુ"
        case .marathi: return "मर"
        }
    }
    
    /// Language code for Google Cloud Speech-to-Text API
    var googleLanguageCode: String {
        switch self {
        case .english, .hinglish: return "en-IN"
        case .hindi: return "hi-IN"
        case .punjabi: return "pa-IN"
        case .gujarati: return "gu-IN"
        case .marathi: return "mr-IN"
        }
    }
    
    /// Language code for Reverie API
    var reverieLanguageCode: String {
        switch self {
        case .english: return "en"
        case .hindi, .hinglish: return "hi"
        case .punjabi: return "pa"
        case .gujarati: return "gu"
        case .marathi: return "mr"
        }
    }
    
    /// Language code for Apple Speech Recognition
    var appleLocaleIdentifier: String {
        switch self {
        case .english, .hinglish: return "en-IN"
        case .hindi: return "hi-IN"
        case .punjabi: return "pa-IN"
        case .gujarati: return "gu-IN"
        case .marathi: return "mr-IN"
        }
    }
    
    /// Preferred speech provider for optimal recognition accuracy
    var preferredProvider: SpeechProviderType {
        switch self {
        case .punjabi, .gujarati, .marathi: return .reverie  // Better support for regional languages
        case .hindi: return .reverie  // Reverie has better Hindi support
        case .english: return .google   // Google excels at English
        case .hinglish: return .google  // Google handles code-switching better
        }
    }
    
    /// Fallback provider if preferred provider fails
    var fallbackProvider: SpeechProviderType? {
        switch self {
        case .hindi: return .google
        case .english, .hinglish: return .reverie
        case .punjabi, .gujarati, .marathi: return .google
        }
    }
    
    /// Indicates if the language supports romanization output
    var supportsRomanization: Bool {
        switch self {
        case .english, .hinglish: return false  // Already in Roman script
        case .hindi, .punjabi, .gujarati, .marathi: return true
        }
    }
    
    /// Script type for the language
    var scriptType: ScriptType {
        switch self {
        case .english, .hinglish: return .latin
        case .hindi, .marathi: return .devanagari
        case .punjabi: return .gurmukhi
        case .gujarati: return .gujarati
        }
    }
    
    /// ISO 639-1 language code
    var isoCode: String {
        switch self {
        case .english, .hinglish: return "en"
        case .hindi: return "hi"
        case .punjabi: return "pa"
        case .gujarati: return "gu"
        case .marathi: return "mr"
        }
    }
    
    /// Flag emoji for the language (using India flag for all)
    var flagEmoji: String {
        return "🇮🇳"
    }
    
    /// Indicates if this is a code-switching language (mix of languages)
    var isCodeSwitching: Bool {
        return self == .hinglish
    }
    
    /// Returns languages grouped by script type for UI organization
    static var languagesByScript: [ScriptType: [SupportedLanguage]] {
        return [
            .latin: [.english, .hinglish],
            .devanagari: [.hindi, .marathi],
            .gurmukhi: [.punjabi],
            .gujarati: [.gujarati]
        ]
    }
    
    /// Returns the most commonly used languages first
    static var sortedByPopularity: [SupportedLanguage] {
        return [.hinglish, .hindi, .english, .punjabi, .gujarati, .marathi]
    }
}

/// Script types for different Indian languages
enum ScriptType: String, CaseIterable {
    case latin = "latin"
    case devanagari = "devanagari"
    case gurmukhi = "gurmukhi"
    case gujarati = "gujarati"
    
    var displayName: String {
        switch self {
        case .latin: return "Latin"
        case .devanagari: return "देवनागरी (Devanagari)"
        case .gurmukhi: return "ਗੁਰਮੁਖੀ (Gurmukhi)"
        case .gujarati: return "ગુજરાતી (Gujarati)"
        }
    }
}

/// Extension for language detection and validation
extension SupportedLanguage {
    /// Attempts to detect language from text content
    /// This is a basic implementation - can be enhanced with ML models
    static func detectLanguage(from text: String) -> SupportedLanguage {
        let lowercased = text.lowercased()
        
        // Check for English words
        let englishWords = ["the", "and", "is", "are", "was", "were", "have", "has"]
        let englishWordCount = englishWords.filter { lowercased.contains($0) }.count
        
        // Check for Hindi words in Roman script (Hinglish indicators)
        let hinglishWords = ["hai", "hain", "tha", "thi", "kya", "kaise", "kahan", "kab"]
        let hinglishWordCount = hinglishWords.filter { lowercased.contains($0) }.count
        
        // Check for Devanagari script
        let devanagariRange = UnicodeScalar("\u{0900}")...UnicodeScalar("\u{097F}")
        let hasDevanagari = text.unicodeScalars.contains { devanagariRange.contains($0) }
        
        // Check for Gurmukhi script
        let gurmukhiRange = UnicodeScalar("\u{0A00}")...UnicodeScalar("\u{0A7F}")
        let hasGurmukhi = text.unicodeScalars.contains { gurmukhiRange.contains($0) }
        
        // Check for Gujarati script
        let gujaratiRange = UnicodeScalar("\u{0A80}")...UnicodeScalar("\u{0AFF}")
        let hasGujarati = text.unicodeScalars.contains { gujaratiRange.contains($0) }
        
        // Language detection logic
        if hasGurmukhi {
            return .punjabi
        } else if hasGujarati {
            return .gujarati
        } else if hasDevanagari {
            return .hindi  // Could be Hindi or Marathi, defaulting to Hindi
        } else if hinglishWordCount > englishWordCount {
            return .hinglish
        } else {
            return .english
        }
    }
    
    /// Validates if the given text is likely in this language
    func isLikelyLanguage(for text: String) -> Bool {
        let detectedLanguage = SupportedLanguage.detectLanguage(from: text)
        return detectedLanguage == self || 
               (self == .hinglish && detectedLanguage == .hindi) ||
               (self == .hindi && detectedLanguage == .hinglish)
    }
}