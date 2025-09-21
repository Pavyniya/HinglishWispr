//
//  TranscriptionResult.swift
//  HinglishWispr
//
//  Created on 19/09/2025
//  Real-time voice dictation for Hindi, Hinglish, and Punjabi speech
//

import Foundation

/// Result of a speech recognition session
struct TranscriptionResult {
    let text: String
    let confidence: Float
    let isFinal: Bool
    let languageDetected: SupportedLanguage?
    let timestamp: Date
    let provider: SpeechProviderType
    let alternatives: [TranscriptionAlternative]
    let wordTimestamps: [WordTimestamp]
    
    /// Creates a transcription result
    init(
        text: String,
        confidence: Float,
        isFinal: Bool = false,
        languageDetected: SupportedLanguage? = nil,
        timestamp: Date = Date(),
        provider: SpeechProviderType,
        alternatives: [TranscriptionAlternative] = [],
        wordTimestamps: [WordTimestamp] = []
    ) {
        self.text = text
        self.confidence = confidence
        self.isFinal = isFinal
        self.languageDetected = languageDetected
        self.timestamp = timestamp
        self.provider = provider
        self.alternatives = alternatives
        self.wordTimestamps = wordTimestamps
    }
    
    /// Indicates if the transcription result is reliable
    var isReliable: Bool {
        return confidence >= 0.7 && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    
    /// Duration of the transcribed segment
    var duration: TimeInterval? {
        guard let first = wordTimestamps.first,
              let last = wordTimestamps.last else { return nil }
        return last.endTime - first.startTime
    }
    
    /// Word count in the transcription
    var wordCount: Int {
        return text.components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .count
    }
    
    /// Creates a romanized version if the original is in a non-Latin script
    var romanizedText: String? {
        guard let language = languageDetected,
              language.supportsRomanization else { return nil }
        
        // This would integrate with romanization services
        // For now, return the original text
        return text
    }
}

/// Alternative transcription hypothesis
struct TranscriptionAlternative {
    let text: String
    let confidence: Float
    let languageDetected: SupportedLanguage?
    
    var isReliable: Bool {
        return confidence >= 0.5
    }
}

/// Timestamp information for individual words
struct WordTimestamp {
    let word: String
    let startTime: TimeInterval
    let endTime: TimeInterval
    let confidence: Float
    let speakerTag: Int?  // For speaker diarization
    
    var duration: TimeInterval {
        return endTime - startTime
    }
    
    var isReliable: Bool {
        return confidence >= 0.6
    }
}

/// Collection of transcription results for session management
class TranscriptionSession {
    private(set) var results: [TranscriptionResult] = []
    private(set) var sessionId: String
    private(set) var startTime: Date
    private(set) var endTime: Date?
    private(set) var language: SupportedLanguage
    
    init(sessionId: String = UUID().uuidString, language: SupportedLanguage) {
        self.sessionId = sessionId
        self.startTime = Date()
        self.language = language
    }
    
    /// Adds a new transcription result to the session
    func addResult(_ result: TranscriptionResult) {
        results.append(result)
    }
    
    /// Ends the transcription session
    func endSession() {
        endTime = Date()
    }
    
    /// Combined text from all final results
    var fullTranscription: String {
        return results
            .filter { $0.isFinal }
            .map { $0.text }
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
    
    /// Latest partial result (non-final)
    var latestPartialResult: TranscriptionResult? {
        return results
            .filter { !$0.isFinal }
            .last
    }
    
    /// Average confidence across all final results
    var averageConfidence: Float {
        let finalResults = results.filter { $0.isFinal }
        guard !finalResults.isEmpty else { return 0.0 }
        
        let totalConfidence = finalResults.reduce(0) { $0 + $1.confidence }
        return totalConfidence / Float(finalResults.count)
    }
    
    /// Total duration of the session
    var totalDuration: TimeInterval {
        guard let endTime = endTime else {
            return Date().timeIntervalSince(startTime)
        }
        return endTime.timeIntervalSince(startTime)
    }
    
    /// Total word count across all final results
    var totalWordCount: Int {
        return results
            .filter { $0.isFinal }
            .reduce(0) { $0 + $1.wordCount }
    }
    
    /// Words per minute calculation
    var wordsPerMinute: Double {
        let minutes = totalDuration / 60.0
        guard minutes > 0 else { return 0 }
        return Double(totalWordCount) / minutes
    }
    
    /// Export session data as dictionary for analytics
    func exportData() -> [String: Any] {
        return [
            "sessionId": sessionId,
            "startTime": startTime.timeIntervalSince1970,
            "endTime": endTime?.timeIntervalSince1970 ?? Date().timeIntervalSince1970,
            "language": language.rawValue,
            "totalDuration": totalDuration,
            "totalWords": totalWordCount,
            "averageConfidence": averageConfidence,
            "wordsPerMinute": wordsPerMinute,
            "resultCount": results.count,
            "providers": Array(Set(results.map { $0.provider.rawValue }))
        ]
    }
}

/// Statistics for transcription analysis
struct TranscriptionStatistics {
    let totalSessions: Int
    let totalDuration: TimeInterval
    let totalWords: Int
    let averageConfidence: Float
    let languageDistribution: [SupportedLanguage: Int]
    let providerDistribution: [SpeechProviderType: Int]
    let averageWordsPerMinute: Double
    let successRate: Float  // Percentage of reliable transcriptions
    
    /// Creates statistics from multiple sessions
    static func from(sessions: [TranscriptionSession]) -> TranscriptionStatistics {
        let totalDuration = sessions.reduce(0) { $0 + $1.totalDuration }
        let totalWords = sessions.reduce(0) { $0 + $1.totalWordCount }
        
        var languageDistribution: [SupportedLanguage: Int] = [:]
        var providerDistribution: [SpeechProviderType: Int] = [:]
        var totalConfidence: Float = 0
        var reliableResults = 0
        var totalResults = 0
        
        for session in sessions {
            languageDistribution[session.language] = (languageDistribution[session.language] ?? 0) + 1
            totalConfidence += session.averageConfidence
            
            for result in session.results where result.isFinal {
                providerDistribution[result.provider] = (providerDistribution[result.provider] ?? 0) + 1
                if result.isReliable {
                    reliableResults += 1
                }
                totalResults += 1
            }
        }
        
        let averageConfidence = sessions.isEmpty ? 0 : totalConfidence / Float(sessions.count)
        let successRate = totalResults == 0 ? 0 : Float(reliableResults) / Float(totalResults)
        let averageWPM = totalDuration > 0 ? (Double(totalWords) / (totalDuration / 60.0)) : 0
        
        return TranscriptionStatistics(
            totalSessions: sessions.count,
            totalDuration: totalDuration,
            totalWords: totalWords,
            averageConfidence: averageConfidence,
            languageDistribution: languageDistribution,
            providerDistribution: providerDistribution,
            averageWordsPerMinute: averageWPM,
            successRate: successRate
        )
    }
    
    /// Formatted string for displaying statistics
    var formattedSummary: String {
        let durationMinutes = Int(totalDuration / 60)
        let durationSeconds = Int(totalDuration.truncatingRemainder(dividingBy: 60))
        
        return """
        📊 Transcription Statistics
        
        Sessions: \(totalSessions)
        Duration: \(durationMinutes)m \(durationSeconds)s
        Words: \(totalWords)
        Avg Confidence: \(String(format: "%.1f", averageConfidence * 100))%
        Success Rate: \(String(format: "%.1f", successRate * 100))%
        Speed: \(String(format: "%.1f", averageWordsPerMinute)) WPM
        """
    }
}