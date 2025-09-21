//
//  TranscriptionQualityFilter.swift
//  HinglishWispr
//
//  Created on 19/09/2025.
//

import Foundation

/// Filters and enhances transcription results based on confidence and quality metrics
class TranscriptionQualityFilter {
    
    // MARK: - Configuration
    private struct Config {
        static let minimumConfidence: Float = 0.3           // Minimum confidence to accept transcription
        static let highConfidenceThreshold: Float = 0.7     // Threshold for high-quality transcription
        static let minimumWordLength = 2                     // Minimum characters per word to be valid
        static let maximumEmptyResults = 3                   // Max consecutive empty results before suggesting mic check
        static let duplicateDetectionWindow = 5              // Number of recent results to check for duplicates
    }
    
    // MARK: - State Management
    private var recentTranscriptions: [FilteredTranscription] = []
    private var consecutiveEmptyResults = 0
    private var totalProcessedResults = 0
    private var acceptedResults = 0
    private var rejectedResults = 0
    
    // MARK: - Quality Metrics
    var acceptanceRate: Float {
        guard totalProcessedResults > 0 else { return 0.0 }
        return Float(acceptedResults) / Float(totalProcessedResults)
    }
    
    var hasFrequentEmptyResults: Bool {
        return consecutiveEmptyResults >= Config.maximumEmptyResults
    }
    
    // MARK: - Main Filtering Method
    func filterTranscription(
        text: String,
        confidence: Float,
        provider: String,
        requestId: String? = nil
    ) -> FilteredTranscription {
        
        totalProcessedResults += 1
        
        let cleanedText = cleanTranscriptionText(text)
        let qualityScore = calculateQualityScore(text: cleanedText, confidence: confidence)
        let shouldAccept = shouldAcceptTranscription(text: cleanedText, confidence: confidence, qualityScore: qualityScore)
        
        let result = FilteredTranscription(
            originalText: text,
            filteredText: shouldAccept ? cleanedText : "",
            confidence: confidence,
            qualityScore: qualityScore,
            provider: provider,
            requestId: requestId,
            timestamp: Date(),
            accepted: shouldAccept,
            rejectionReason: shouldAccept ? nil : determineRejectionReason(text: cleanedText, confidence: confidence)
        )
        
        updateStatistics(result: result)
        updateRecentHistory(result: result)
        logFilterResult(result: result)
        
        return result
    }
    
    // MARK: - Text Cleaning and Processing
    
    private func cleanTranscriptionText(_ text: String) -> String {
        var cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        
        // Remove excessive punctuation
        cleaned = cleaned.replacingOccurrences(of: "।+", with: "।", options: .regularExpression)
        cleaned = cleaned.replacingOccurrences(of: "\\?+", with: "?", options: .regularExpression)
        cleaned = cleaned.replacingOccurrences(of: "\\.+", with: "।", options: .regularExpression)
        
        // Remove extra whitespace
        cleaned = cleaned.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        
        // Remove common filler words that APIs sometimes add incorrectly
        let fillerWords = ["um", "uh", "er", "आह", "एह", "उम"]
        for filler in fillerWords {
            cleaned = cleaned.replacingOccurrences(of: "\\b\(filler)\\b", with: "", options: [.regularExpression, .caseInsensitive])
        }
        
        return cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    
    private func calculateQualityScore(text: String, confidence: Float) -> Float {
        var score: Float = 0.0
        
        // Base confidence contribution (40% weight)
        score += confidence * 0.4
        
        // Text length contribution (20% weight)
        let textLength = Float(text.count)
        let lengthScore = min(1.0, textLength / 50.0) // Normalize to 50 characters
        score += lengthScore * 0.2
        
        // Word count contribution (20% weight)
        let wordCount = Float(text.components(separatedBy: .whitespaces).filter { !$0.isEmpty }.count)
        let wordScore = min(1.0, wordCount / 10.0) // Normalize to 10 words
        score += wordScore * 0.2
        
        // Character diversity contribution (10% weight)
        let uniqueChars = Set(text.lowercased()).count
        let diversityScore = min(1.0, Float(uniqueChars) / 20.0) // Normalize to 20 unique characters
        score += Float(diversityScore) * 0.1
        
        // Penalize very short words (10% weight)
        let words = text.components(separatedBy: .whitespaces).filter { !$0.isEmpty }
        let validWords = words.filter { $0.count >= Config.minimumWordLength }
        let validWordRatio = words.isEmpty ? 0.0 : Float(validWords.count) / Float(words.count)
        score += validWordRatio * 0.1
        
        return min(1.0, score)
    }
    
    private func shouldAcceptTranscription(text: String, confidence: Float, qualityScore: Float) -> Bool {
        // Reject empty text
        guard !text.isEmpty else { return false }
        
        // Reject very low confidence
        guard confidence >= Config.minimumConfidence else { return false }
        
        // Reject very short text with low confidence
        if text.count < 3 && confidence < 0.5 {
            return false
        }
        
        // Check for recent duplicates
        if isDuplicateOfRecentTranscription(text) {
            return false
        }
        
        // Accept high-quality results
        if qualityScore > 0.8 {
            return true
        }
        
        // Accept high-confidence results even with moderate quality
        if confidence > Config.highConfidenceThreshold {
            return true
        }
        
        // For moderate confidence, require reasonable quality
        return qualityScore > 0.5
    }
    
    private func isDuplicateOfRecentTranscription(_ text: String) -> Bool {
        let recentTexts = recentTranscriptions
            .suffix(Config.duplicateDetectionWindow)
            .compactMap { $0.accepted ? $0.filteredText : nil }
        
        return recentTexts.contains { $0.lowercased() == text.lowercased() }
    }
    
    private func determineRejectionReason(text: String, confidence: Float) -> String {
        if text.isEmpty {
            return "Empty transcription"
        }
        
        if confidence < Config.minimumConfidence {
            return "Low confidence (\(String(format: "%.2f", confidence)))"
        }
        
        if text.count < 3 && confidence < 0.5 {
            return "Too short with low confidence"
        }
        
        if isDuplicateOfRecentTranscription(text) {
            return "Duplicate of recent transcription"
        }
        
        return "Quality score too low"
    }
    
    // MARK: - Statistics and History Management
    
    private func updateStatistics(result: FilteredTranscription) {
        if result.accepted {
            acceptedResults += 1
            consecutiveEmptyResults = 0
        } else {
            rejectedResults += 1
            if result.originalText.isEmpty {
                consecutiveEmptyResults += 1
            }
        }
    }
    
    private func updateRecentHistory(result: FilteredTranscription) {
        recentTranscriptions.append(result)
        
        // Keep only recent results to prevent memory growth
        if recentTranscriptions.count > 50 {
            recentTranscriptions.removeFirst(recentTranscriptions.count - 50)
        }
    }
    
    private func logFilterResult(result: FilteredTranscription) {
        let status = result.accepted ? "✅ ACCEPTED" : "❌ REJECTED"
        let confidenceStr = String(format: "%.3f", result.confidence)
        let qualityStr = String(format: "%.3f", result.qualityScore)
        
        if result.accepted {
            print("🔍 [Filter] \(status) | '\(result.filteredText)' | Conf: \(confidenceStr) | Quality: \(qualityStr) | Provider: \(result.provider)")
        } else {
            print("🔍 [Filter] \(status) | \(result.rejectionReason ?? "Unknown reason") | Conf: \(confidenceStr) | Quality: \(qualityStr)")
        }
    }
    
    // MARK: - Public Interface
    
    func getStatistics() -> QualityFilterStatistics {
        return QualityFilterStatistics(
            totalProcessed: totalProcessedResults,
            accepted: acceptedResults,
            rejected: rejectedResults,
            acceptanceRate: acceptanceRate,
            consecutiveEmptyResults: consecutiveEmptyResults,
            hasQualityIssues: hasFrequentEmptyResults
        )
    }
    
    func getRecentTranscriptions(limit: Int = 10) -> [FilteredTranscription] {
        return Array(recentTranscriptions.suffix(limit))
    }
    
    func reset() {
        recentTranscriptions.removeAll()
        consecutiveEmptyResults = 0
        totalProcessedResults = 0
        acceptedResults = 0
        rejectedResults = 0
        
        print("🔄 [Filter] Transcription quality filter reset")
    }
    
    func getSuggestionForUser() -> String? {
        if hasFrequentEmptyResults {
            return "📱 Try speaking closer to your device's microphone for better recognition"
        }
        
        if acceptanceRate < 0.3 && totalProcessedResults > 10 {
            return "🎙️ Consider speaking more clearly or checking your microphone"
        }
        
        return nil
    }
}

// MARK: - Supporting Structures

struct FilteredTranscription {
    let originalText: String
    let filteredText: String
    let confidence: Float
    let qualityScore: Float
    let provider: String
    let requestId: String?
    let timestamp: Date
    let accepted: Bool
    let rejectionReason: String?
    
    var isHighQuality: Bool {
        return accepted && confidence > 0.7 && qualityScore > 0.8
    }
    
    var displayText: String {
        return accepted ? filteredText : ""
    }
}

struct QualityFilterStatistics {
    let totalProcessed: Int
    let accepted: Int
    let rejected: Int
    let acceptanceRate: Float
    let consecutiveEmptyResults: Int
    let hasQualityIssues: Bool
}