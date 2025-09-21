//
//  SpeechProvider.swift
//  HinglishWispr
//
//  Core speech recognition provider protocol and related types
//

import Foundation

// MARK: - Speech Provider Type Enum
enum SpeechProviderType: String, CaseIterable, Codable {
    case apple = "apple"
    case google = "google"
    case reverie = "reverie"
    
    var displayName: String {
        switch self {
        case .apple:
            return "Apple Speech"
        case .google:
            return "Google Speech"
        case .reverie:
            return "Reverie API"
        }
    }
}

// MARK: - Speech Provider Error Enum
enum SpeechProviderError: Error, LocalizedError {
    case serviceUnavailable
    case invalidConfiguration
    case authenticationFailed
    case quotaExceeded
    case networkError(Error)
    case processingError(String)
    case unsupportedLanguage
    case permissionDenied
    
    var errorDescription: String? {
        switch self {
        case .serviceUnavailable:
            return "Speech service is currently unavailable"
        case .invalidConfiguration:
            return "Invalid speech service configuration"
        case .authenticationFailed:
            return "Authentication failed for speech service"
        case .quotaExceeded:
            return "Speech service quota exceeded"
        case .networkError(let error):
            return "Network error: \(error.localizedDescription)"
        case .processingError(let message):
            return "Processing error: \(message)"
        case .unsupportedLanguage:
            return "Language not supported by this speech provider"
        case .permissionDenied:
            return "Microphone permission denied"
        }
    }
}

// MARK: - Recognition Configuration
struct RecognitionConfig {
    let language: SupportedLanguage
    let sampleRateHertz: Int
    let audioChannelCount: Int
    let enableAutomaticPunctuation: Bool
    let enableWordTimeOffsets: Bool
    let enableWordConfidence: Bool
    let maxAlternatives: Int
    let profanityFilter: Bool
    let enableVoiceActivityDetection: Bool
    
    init(
        language: SupportedLanguage,
        sampleRateHertz: Int = 16000,
        audioChannelCount: Int = 1,
        enableAutomaticPunctuation: Bool = true,
        enableWordTimeOffsets: Bool = false,
        enableWordConfidence: Bool = true,
        maxAlternatives: Int = 1,
        profanityFilter: Bool = false,
        enableVoiceActivityDetection: Bool = true
    ) {
        self.language = language
        self.sampleRateHertz = sampleRateHertz
        self.audioChannelCount = audioChannelCount
        self.enableAutomaticPunctuation = enableAutomaticPunctuation
        self.enableWordTimeOffsets = enableWordTimeOffsets
        self.enableWordConfidence = enableWordConfidence
        self.maxAlternatives = maxAlternatives
        self.profanityFilter = profanityFilter
        self.enableVoiceActivityDetection = enableVoiceActivityDetection
    }
}

// MARK: - Speech Provider Protocol
protocol SpeechProvider {
    var providerType: SpeechProviderType { get }
    var isAvailable: Bool { get }
    var supportedLanguages: [SupportedLanguage] { get }
    
    /// Configure the provider with necessary settings
    func configure(config: RecognitionConfig) throws
    
    /// Start continuous recognition
    func startContinuousRecognition(
        config: RecognitionConfig,
        onPartialResult: @escaping (String) -> Void,
        onFinalResult: @escaping (TranscriptionResult) -> Void,
        onError: @escaping (SpeechProviderError) -> Void
    )
    
    /// Stop continuous recognition
    func stopContinuousRecognition()
    
    /// Process a single audio chunk for recognition
    func processAudio(
        data: Data,
        config: RecognitionConfig,
        isLast: Bool,
        completion: @escaping (Result<TranscriptionResult, SpeechProviderError>) -> Void
    )
    
    /// Process entire audio data for recognition
    func recognizeAudio(
        data: Data,
        config: RecognitionConfig,
        completion: @escaping (Result<TranscriptionResult, SpeechProviderError>) -> Void
    )
    
    /// Check if provider supports a specific language
    func supportsLanguage(_ language: SupportedLanguage) -> Bool
    
    /// Get current recognition status
    var isRecognizing: Bool { get }
    
    /// Cleanup resources
    func cleanup()
}

// MARK: - Default Protocol Implementation
extension SpeechProvider {
    func supportsLanguage(_ language: SupportedLanguage) -> Bool {
        return supportedLanguages.contains(language)
    }
    
    var isAvailable: Bool {
        return true // Override in implementations if needed
    }
    
    func cleanup() {
        // Default empty implementation
    }
}