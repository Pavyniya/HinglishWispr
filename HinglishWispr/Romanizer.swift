//
//  Romanizer.swift
//  HinglishWispr
//
//  Provides transliteration (romanization) utilities for Indian scripts
//

import Foundation

/// Romanization style options
enum RomanizationStyle: String {
    case hinglish   // Latin without diacritics + common Hinglish preferences
    case vanilla    // ICU ToLatin without tweaks
}

/// Lightweight transliterator leveraging ICU via CFStringTransform
struct Romanizer {
    /// Romanize input text from Devanagari/Gurmukhi/Gujarati to Latin.
    /// - Parameters:
    ///   - text: Input string (can be mixed script)
    ///   - language: Target language context (affects minor tweaks)
    ///   - style: RomanizationStyle (default .hinglish)
    ///   - lowercase: Whether to lowercase result (default true for keyboard-like output)
    /// - Returns: Romanized string (best effort). If already Latin, returns normalized text.
    static func romanize(_ text: String,
                         language: SupportedLanguage,
                         style: RomanizationStyle = .hinglish,
                         lowercase: Bool = true) -> String {
        guard !text.isEmpty else { return text }

        // Quick path: Latin scripts (English/Hinglish) — normalize punctuation and spacing
        if language.scriptType == .latin {
            return normalizeLatin(text, lowercase: lowercase)
        }

        let mutable: NSMutableString = NSMutableString(string: text)
        // 1) To Latin (with diacritics)
        CFStringTransform(mutable, nil, kCFStringTransformToLatin, false)

        var out = mutable as String

        switch style {
        case .vanilla:
            // Keep diacritics, only light normalization
            out = normalizePunctuation(out)
        case .hinglish:
            // 2) Strip diacritics for Hinglish look
            let m2: NSMutableString = NSMutableString(string: out)
            CFStringTransform(m2, nil, kCFStringTransformStripCombiningMarks, false)
            out = m2 as String

            // 3) Hinglish tweaks (conservative defaults)
            out = applyHinglishTweaks(out, for: language)
        }

        // 4) Collapse spaces and casing
        out = collapseWhitespace(out)
        if lowercase { out = out.lowercased() }
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Helpers

    private static func applyHinglishTweaks(_ s: String, for language: SupportedLanguage) -> String {
        var out = s
        // Prefer 'w' over 'v' is a common Hinglish preference (optional)
        out = out.replacingOccurrences(of: "v", with: "w")
        // Nasal consonants/marks to 'n'
        let nasalChars = ["ṃ", "ṁ", "ṅ", "ñ", "ṇ", "ँ", "ं", "ङ", "ञ", "ण"]
        for ch in nasalChars { out = out.replacingOccurrences(of: ch, with: "n") }
        // Devanagari danda to period
        out = out.replacingOccurrences(of: "।", with: ".")
        // Remove weird quotes
        out = out.replacingOccurrences(of: "ʼ", with: "'")
        // Normalize punctuation spacing
        out = normalizePunctuation(out)
        return out
    }

    private static func normalizeLatin(_ s: String, lowercase: Bool) -> String {
        var out = s
        out = normalizePunctuation(out)
        out = collapseWhitespace(out)
        if lowercase { out = out.lowercased() }
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func normalizePunctuation(_ s: String) -> String {
        var out = s
        // Replace multiple spaces before punctuation
        let nsOut1 = out as NSString
        let replaced1 = nsOut1.replacingOccurrences(of: "\\s+([,.!?])", with: "$1", options: .regularExpression, range: NSRange(location: 0, length: nsOut1.length))
        
        // Ensure a space after punctuation if missing
        let nsOut2 = replaced1 as NSString
        let replaced2 = nsOut2.replacingOccurrences(of: "([,.!?])(\\S)", with: "$1 $2", options: .regularExpression, range: NSRange(location: 0, length: nsOut2.length))
        
        // Replace Hindi danda
        out = (replaced2 as NSString).replacingOccurrences(of: "।", with: ".")
        return out
    }

    private static func collapseWhitespace(_ s: String) -> String {
        let ns = s as NSString
        return ns.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression, range: NSRange(location: 0, length: ns.length))
    }
}
