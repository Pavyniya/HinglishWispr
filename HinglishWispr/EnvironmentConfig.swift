//
//  EnvironmentConfig.swift
//  HinglishWispr
//
//  Created on 19/09/2025
//  Real-time voice dictation for Hindi, Hinglish, and Punjabi speech
//

import Foundation
import Combine

/// Manages environment configuration and API credentials
class EnvironmentConfig: ObservableObject {
    static let shared = EnvironmentConfig()
    
    private let configFileName = "Config"
    private let configFileExtension = "plist"
    
    private var config: [String: Any] = [:]
    
    private init() {
        loadConfiguration()
    }
    
    // MARK: - API Configuration
    
    /// Google Cloud Speech-to-Text API Key
    var googleCloudAPIKey: String {
        return getString(for: "GoogleCloudAPIKey") ?? ""
    }
    
    /// Google Cloud Project ID
    var googleCloudProjectID: String {
        return getString(for: "GoogleCloudProjectID") ?? ""
    }
    
    /// Reverie API Key
    var reverieAPIKey: String {
        return getString(for: "ReverieAPIKey") ?? ""
    }
    
    /// Reverie App ID
    var reverieAppID: String {
        return getString(for: "ReverieAppID") ?? ""
    }
    
    /// Reverie Base URL
    var reverieBaseURL: String {
        return getString(for: "ReverieBaseURL") ?? "https://revapi.reverieinc.com"
    }
    
    // MARK: - Audio Configuration
    
    /// Default audio sample rate
    var audioSampleRate: Int {
        return getInt(for: "AudioSampleRate") ?? 16000
    }
    
    /// Default audio channels
    var audioChannels: Int {
        return getInt(for: "AudioChannels") ?? 1
    }
    
    /// Default audio bit depth
    var audioBitDepth: Int {
        return getInt(for: "AudioBitDepth") ?? 16
    }
    
    /// Audio buffer size
    var audioBufferSize: Int {
        // Prefer ~20ms frames at 16kHz => ~320 samples
        return getInt(for: "AudioBufferSize") ?? 320
    }
    
    /// Maximum audio chunk size in bytes
    var maxAudioChunkSize: Int {
        return getInt(for: "MaxAudioChunkSize") ?? 32000
    }
    
    // MARK: - Recognition Configuration
    
    /// Enable partial results during recognition
    var enablePartialResults: Bool {
        return getBool(for: "EnablePartialResults") ?? true
    }
    
    /// Enable automatic punctuation
    var enableAutomaticPunctuation: Bool {
        return getBool(for: "EnableAutomaticPunctuation") ?? true
    }
    
    /// Enable profanity filter
    var enableProfanityFilter: Bool {
        return getBool(for: "EnableProfanityFilter") ?? false
    }
    
    /// Maximum number of recognition alternatives
    var maxAlternatives: Int {
        return getInt(for: "MaxAlternatives") ?? 3
    }
    
    /// Recognition timeout in seconds
    var recognitionTimeoutSeconds: Double {
        return getDouble(for: "RecognitionTimeoutSeconds") ?? 30.0
    }
    
    // MARK: - Network Configuration
    
    /// Network request timeout
    var networkTimeoutSeconds: Double {
        return getDouble(for: "NetworkTimeoutSeconds") ?? 15.0
    }
    
    /// Maximum retry attempts for network requests
    var maxRetryAttempts: Int {
        return getInt(for: "MaxRetryAttempts") ?? 3
    }
    
    /// Retry delay in seconds
    var retryDelaySeconds: Double {
        return getDouble(for: "RetryDelaySeconds") ?? 2.0
    }
    
    // MARK: - App Configuration
    
    /// Enable analytics
    var enableAnalytics: Bool {
        return getBool(for: "EnableAnalytics") ?? true
    }
    
    /// Enable crash reporting
    var enableCrashReporting: Bool {
        return getBool(for: "EnableCrashReporting") ?? true
    }
    
    /// Enable debug logging
    var enableDebugLogging: Bool {
        return getBool(for: "EnableDebugLogging") ?? false
    }
    
    // MARK: - Production Enhancement Configuration
    
    /// Romanization / Output Settings
    var enableRomanizationOutput: Bool {
        return getBool(for: "EnableRomanizationOutput") ?? true
    }
    
    var romanizationStyle: RomanizationStyle {
        let raw = getString(for: "RomanizationStyle") ?? "hinglish"
        return RomanizationStyle(rawValue: raw) ?? .hinglish
    }
    
    var romanizeLowercaseOutput: Bool {
        return getBool(for: "RomanizeLowercaseOutput") ?? true
    }
    
    /// Provider override (optional). If set, overrides language-preferred provider.
    var preferredProviderOverride: SpeechProviderType? {
        let value = getString(for: "PreferredProviderOverride") ?? ""
        if value.isEmpty { return nil }
        return SpeechProviderType(rawValue: value)
    }
    
    /// Voice Activity Detection Settings
    var enableVAD: Bool {
        return getBool(for: "EnableVAD") ?? true
    }
    
    /// Optional pre-EQ filtering (HP/LP) before capture pipeline
    var enableAudioPreEQ: Bool {
        return getBool(for: "EnableAudioPreEQ") ?? true
    }
    
    var preEQHighPassHz: Double {
        return getDouble(for: "PreEQHighPassHz") ?? 100.0
    }
    
    var preEQLowPassHz: Double {
        return getDouble(for: "PreEQLowPassHz") ?? 4000.0
    }
    
    var vadEnergyThreshold: Double {
        return getDouble(for: "VADEnergyThreshold") ?? 0.001
    }
    
    var vadZeroCrossingThreshold: Int {
        return getInt(for: "VADZeroCrossingThreshold") ?? 20
    }
    
    var vadSpeechFrameRatio: Double {
        return getDouble(for: "VADSpeechFrameRatio") ?? 0.3
    }
    
    var vadMinimumSpeechDuration: Double {
        return getDouble(for: "VADMinimumSpeechDuration") ?? 0.5
    }
    
    var vadSilenceTimeout: Double {
        return getDouble(for: "VADSilenceTimeout") ?? 2.0
    }
    
    /// Quality Filtering Settings
    var enableQualityFilter: Bool {
        return getBool(for: "EnableQualityFilter") ?? true
    }
    
    var minimumConfidenceThreshold: Double {
        return getDouble(for: "MinimumConfidenceThreshold") ?? 0.3
    }
    
    var highConfidenceThreshold: Double {
        return getDouble(for: "HighConfidenceThreshold") ?? 0.7
    }
    
    var minimumWordLength: Int {
        return getInt(for: "MinimumWordLength") ?? 2
    }
    
    var maxConsecutiveEmptyResults: Int {
        return getInt(for: "MaxConsecutiveEmptyResults") ?? 3
    }
    
    var duplicateDetectionWindow: Int {
        return getInt(for: "DuplicateDetectionWindow") ?? 5
    }
    
    /// Audio Level Monitoring Settings
    var enableAudioLevelMonitoring: Bool {
        return getBool(for: "EnableAudioLevelMonitoring") ?? true
    }
    
    var audioLevelSmoothingFactor: Double {
        return getDouble(for: "AudioLevelSmoothingFactor") ?? 0.8
    }
    
    var lowAudioLevelThreshold: Double {
        return getDouble(for: "LowAudioLevelThreshold") ?? 0.01
    }
    
    var highAudioLevelThreshold: Double {
        return getDouble(for: "HighAudioLevelThreshold") ?? 0.8
    }
    
    /// Production Optimization Settings
    var optimizeForBatteryLife: Bool {
        return getBool(for: "OptimizeForBatteryLife") ?? true
    }
    
    var reduceAPICallsOnSilence: Bool {
        return getBool(for: "ReduceAPICallsOnSilence") ?? true
    }
    
    var enableAdaptiveQuality: Bool {
        return getBool(for: "EnableAdaptiveQuality") ?? true
    }
    
    var maxContinuousRecordingMinutes: Int {
        return getInt(for: "MaxContinuousRecordingMinutes") ?? 10
    }
    
    var autoStopOnInactivity: Bool {
        return getBool(for: "AutoStopOnInactivity") ?? true
    }
    
    var inactivityTimeoutMinutes: Int {
        return getInt(for: "InactivityTimeoutMinutes") ?? 5
    }
    
    /// User Experience Settings
    var showConfidenceScore: Bool {
        return getBool(for: "ShowConfidenceScore") ?? false
    }
    
    var showProviderInfo: Bool {
        return getBool(for: "ShowProviderInfo") ?? false
    }
    
    var enableHapticFeedback: Bool {
        return getBool(for: "EnableHapticFeedback") ?? true
    }
    
    var enableVisualFeedback: Bool {
        return getBool(for: "EnableVisualFeedback") ?? true
    }
    
    var showAudioLevelIndicator: Bool {
        return getBool(for: "ShowAudioLevelIndicator") ?? true
    }
    
    /// Performance Tuning Settings
    var processingQueuePriority: String {
        return getString(for: "ProcessingQueuePriority") ?? "high"
    }
    
    var maxConcurrentAPIRequests: Int {
        return getInt(for: "MaxConcurrentAPIRequests") ?? 2
    }
    
    var memoryPressureThresholdMB: Int {
        return getInt(for: "MemoryPressureThresholdMB") ?? 100
    }
    
    var enableMemoryManagement: Bool {
        return getBool(for: "EnableMemoryManagement") ?? true
    }
    
    /// App version
    var appVersion: String {
        return Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
    }
    
    /// Build number
    var buildNumber: String {
        return Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
    }
    
    // MARK: - Environment Detection
    
    /// Current build configuration
    var buildConfiguration: BuildConfiguration {
        #if DEBUG
        return .debug
        #else
        return .release
        #endif
    }
    
    /// Indicates if running in development environment
    var isDevelopment: Bool {
        return buildConfiguration == .debug
    }
    
    /// Indicates if running in production environment
    var isProduction: Bool {
        return buildConfiguration == .release
    }
    
    // MARK: - Private Methods
    
    private func loadConfiguration() {
        guard let path = Bundle.main.path(forResource: configFileName, ofType: configFileExtension),
              let plist = NSDictionary(contentsOfFile: path) as? [String: Any] else {
            print("⚠️ Warning: Could not load \(configFileName).\(configFileExtension)")
            loadDefaultConfiguration()
            return
        }
        
        config = plist
        
        if isDevelopment {
            print("🔧 Configuration loaded from \(configFileName).\(configFileExtension)")
            validateConfiguration()
        }
    }
    
    private func loadDefaultConfiguration() {
        // Load default configuration values
        config = [
            "AudioSampleRate": 16000,
            "AudioChannels": 1,
            "AudioBitDepth": 16,
            // Prefer ~20ms frames for robust VAD and lower latency
            "AudioBufferSize": 320,
            "MaxAudioChunkSize": 32000,
            "EnablePartialResults": true,
            "EnableAutomaticPunctuation": true,
            "EnableProfanityFilter": false,
            "MaxAlternatives": 3,
            "RecognitionTimeoutSeconds": 30.0,
            "NetworkTimeoutSeconds": 15.0,
            "MaxRetryAttempts": 3,
            "RetryDelaySeconds": 2.0,
            "EnableAnalytics": true,
            "EnableCrashReporting": true,
            "EnableDebugLogging": false,
            "ReverieBaseURL": "https://revapi.reverieinc.com",
            // Pre-EQ options
            "EnableAudioPreEQ": true,
            "PreEQHighPassHz": 100.0,
            "PreEQLowPassHz": 4000.0
        ]
    }
    
    private func validateConfiguration() {
        let requiredKeys = [
            "GoogleCloudAPIKey",
            "ReverieAPIKey", 
            "ReverieAppID"
        ]
        
        for key in requiredKeys {
            if getString(for: key)?.isEmpty ?? true {
                print("⚠️ Warning: Missing or empty configuration for \(key)")
            }
        }
    }
    
    // MARK: - Configuration Getters
    
    private func getString(for key: String) -> String? {
        return config[key] as? String
    }
    
    private func getInt(for key: String) -> Int? {
        return config[key] as? Int
    }
    
    private func getDouble(for key: String) -> Double? {
        return config[key] as? Double
    }
    
    private func getBool(for key: String) -> Bool? {
        return config[key] as? Bool
    }
    
    private func getArray(for key: String) -> [Any]? {
        return config[key] as? [Any]
    }
    
    private func getDictionary(for key: String) -> [String: Any]? {
        return config[key] as? [String: Any]
    }
    
    // MARK: - Dynamic Configuration Updates
    
    // Per-language provider override storage (UserDefaults)
    private let perLanguageOverrideKey = "PreferredProviderOverrides"
    
    /// Returns per-language provider override if set
    func providerOverride(for language: SupportedLanguage) -> SpeechProviderType? {
        let dict = UserDefaults.standard.dictionary(forKey: perLanguageOverrideKey) as? [String: String] ?? [:]
        guard let raw = dict[language.rawValue], let t = SpeechProviderType(rawValue: raw) else { return nil }
        return t
    }
    
    /// Sets or clears per-language provider override and persists in UserDefaults
    func setProviderOverride(_ type: SpeechProviderType?, for language: SupportedLanguage) {
        var dict = UserDefaults.standard.dictionary(forKey: perLanguageOverrideKey) as? [String: String] ?? [:]
        if let type = type {
            dict[language.rawValue] = type.rawValue
        } else {
            dict.removeValue(forKey: language.rawValue)
        }
        UserDefaults.standard.set(dict, forKey: perLanguageOverrideKey)
        if isDevelopment {
            print("🔧 Provider override for \(language.rawValue): \(type?.rawValue ?? "<default>")")
        }
    }
    
    /// Updates a configuration value at runtime
    func updateValue(_ value: Any, for key: String) {
        config[key] = value
        
        if isDevelopment {
            print("🔧 Configuration updated: \(key) = \(value)")
        }
    }
    
    /// Reloads configuration from file
    func reloadConfiguration() {
        loadConfiguration()
    }
    
    /// Exports current configuration for debugging
    func exportConfiguration() -> [String: Any] {
        var exportConfig = config
        
        // Remove sensitive information
        let sensitiveKeys = ["GoogleCloudAPIKey", "ReverieAPIKey"]
        for key in sensitiveKeys {
            if exportConfig[key] != nil {
                exportConfig[key] = "***HIDDEN***"
            }
        }
        
        return exportConfig
    }
}

/// Build configuration types
enum BuildConfiguration {
    case debug
    case release
    
    var description: String {
        switch self {
        case .debug: return "Debug"
        case .release: return "Release"
        }
    }
}

/// Extension for feature flags
extension EnvironmentConfig {
    /// Feature flags for experimental features
    enum FeatureFlag: String {
        case experimentalLanguageDetection = "ExperimentalLanguageDetection"
        case advancedAudioProcessing = "AdvancedAudioProcessing"
        case offlineMode = "OfflineMode"
        case speakerDiarization = "SpeakerDiarization"
        case realTimeTranslation = "RealTimeTranslation"
    }
    
    /// Checks if a feature flag is enabled
    func isFeatureEnabled(_ feature: FeatureFlag) -> Bool {
        return getBool(for: feature.rawValue) ?? false
    }
    
    /// Enables or disables a feature flag
    func setFeature(_ feature: FeatureFlag, enabled: Bool) {
        updateValue(enabled, for: feature.rawValue)
    }
}