//
//  EnhancedErrorHandler.swift
//  HinglishWispr
//
//  Created on 19/09/2025.
//

import Foundation
import Combine

/// Enhanced error handling and user feedback system for production
class EnhancedErrorHandler: ObservableObject {
    
    // MARK: - Published Properties
    @Published var currentError: UserFriendlyError?
    @Published var errorHistory: [ErrorEvent] = []
    @Published var isShowingError = false
    @Published var suggestionForUser: String?
    
    // MARK: - Private Properties
    private var errorCounts: [String: Int] = [:]
    private var lastErrorTime: [String: Date] = [:]
    private let maxErrorHistorySize = 100
    
    // MARK: - Configuration
    private struct Config {
        static let duplicateErrorCooldown: TimeInterval = 30.0    // 30 seconds
        static let maxSameErrorCount = 3                          // Max same error before escalation
        static let errorRateLimitWindow: TimeInterval = 60.0      // 1 minute window
        static let maxErrorsInWindow = 5                          // Max errors per window
    }
    
    // MARK: - Public Methods
    
    /// Processes and handles an error with context
    func handleError(_ error: Error, context: ErrorContext = ErrorContext()) {
        let userFriendlyError = createUserFriendlyError(from: error, context: context)
        let errorEvent = ErrorEvent(error: userFriendlyError, context: context)
        
        // Check if this is a duplicate error that should be suppressed
        if shouldSuppressDuplicateError(userFriendlyError) {
            logError(errorEvent, suppressed: true)
            return
        }
        
        // Check error rate limiting
        if isErrorRateLimited() {
            logError(errorEvent, rateLimited: true)
            return
        }
        
        // Update error tracking
        updateErrorTracking(userFriendlyError)
        
        // Add to history
        addToErrorHistory(errorEvent)
        
        // Set current error for UI
        currentError = userFriendlyError
        isShowingError = true
        
        // Generate user suggestion
        suggestionForUser = generateUserSuggestion(for: userFriendlyError)
        
        logError(errorEvent, suppressed: false)
    }
    
    /// Clears the current error
    func clearError() {
        currentError = nil
        isShowingError = false
        suggestionForUser = nil
    }
    
    /// Gets error statistics
    func getErrorStatistics() -> ErrorStatistics {
        let recentErrors = errorHistory.filter { 
            $0.timestamp.timeIntervalSinceNow > -3600 // Last hour
        }
        
        let errorTypes = Dictionary(grouping: recentErrors) { $0.error.category }
            .mapValues { $0.count }
        
        return ErrorStatistics(
            totalErrors: errorHistory.count,
            recentErrors: recentErrors.count,
            errorsByType: errorTypes,
            mostCommonError: errorCounts.max(by: { $0.value < $1.value })?.key,
            lastErrorTime: errorHistory.last?.timestamp
        )
    }
    
    /// Resets error tracking
    func reset() {
        errorCounts.removeAll()
        lastErrorTime.removeAll()
        errorHistory.removeAll()
        clearError()
        
        print("🔄 Enhanced error handler reset")
    }
    
    // MARK: - Private Methods
    
    private func createUserFriendlyError(from error: Error, context: ErrorContext) -> UserFriendlyError {
        let category = categorizeError(error)
        let severity = determineSeverity(error, context: context)
        let userMessage = generateUserMessage(for: error, category: category)
        let technicalDetails = extractTechnicalDetails(from: error)
        let suggestedActions = generateSuggestedActions(for: error, category: category)
        
        return UserFriendlyError(
            id: UUID(),
            category: category,
            severity: severity,
            userMessage: userMessage,
            technicalDetails: technicalDetails,
            suggestedActions: suggestedActions,
            originalError: error,
            timestamp: Date()
        )
    }
    
    private func categorizeError(_ error: Error) -> ErrorCategory {
        switch error {
        case is SpeechProviderError:
            if let speechError = error as? SpeechProviderError {
                switch speechError {
                case .networkError:
                    return .network
                case .permissionDenied:
                    return .permissions
                case .serviceUnavailable:
                    return .timeout
                case .unsupportedLanguage:
                    return .configuration
                case .processingError:
                    return .recognition
                case .invalidConfiguration:
                    return .configuration
                case .authenticationFailed:
                    return .authentication
                case .quotaExceeded:
                    return .timeout
                }
            }
            return .recognition
        case is URLError:
            return .network
        default:
            if error.localizedDescription.lowercased().contains("network") {
                return .network
            } else if error.localizedDescription.lowercased().contains("permission") {
                return .permissions
            } else if error.localizedDescription.lowercased().contains("audio") {
                return .audio
            }
            return .unknown
        }
    }
    
    private func determineSeverity(_ error: Error, context: ErrorContext) -> ErrorSeverity {
        let category = categorizeError(error)
        let errorCount = errorCounts[error.localizedDescription] ?? 0
        
        switch category {
        case .permissions, .authentication:
            return .critical
        case .network:
            return errorCount > 2 ? .high : .medium
        case .audio, .configuration:
            return .high
        case .recognition, .timeout:
            return errorCount > 3 ? .medium : .low
        case .unknown:
            return .medium
        }
    }
    
    private func generateUserMessage(for error: Error, category: ErrorCategory) -> String {
        switch category {
        case .audio:
            return "There's an issue with audio recording. Please check your microphone permissions and try again."
        case .network:
            return "Unable to connect to speech recognition services. Please check your internet connection."
        case .authentication:
            return "Authentication failed. Please check your API credentials in settings."
        case .permissions:
            return "Microphone permission is required for speech recognition. Please enable it in Settings."
        case .configuration:
            return "There's a configuration issue with the speech recognition service."
        case .recognition:
            return "Speech recognition is temporarily unavailable. Trying fallback service..."
        case .timeout:
            return "The speech recognition request timed out. Please try again."
        case .unknown:
            return "An unexpected error occurred. Please try again."
        }
    }
    
    private func extractTechnicalDetails(from error: Error) -> String {
        var details = "Error: \(type(of: error))\n"
        details += "Description: \(error.localizedDescription)\n"
        
        if let urlError = error as? URLError {
            details += "URL Error Code: \(urlError.code.rawValue)\n"
            if let failingURL = urlError.failingURL {
                details += "Failing URL: \(failingURL.absoluteString)\n"
            }
        }
        
        if let nsError = error as NSError? {
            details += "Domain: \(nsError.domain)\n"
            details += "Code: \(nsError.code)\n"
            if !nsError.userInfo.isEmpty {
                details += "User Info: \(nsError.userInfo)\n"
            }
        }
        
        return details
    }
    
    private func generateSuggestedActions(for error: Error, category: ErrorCategory) -> [String] {
        switch category {
        case .audio:
            return [
                "Check microphone permissions in Settings",
                "Ensure no other apps are using the microphone",
                "Try restarting the app",
                "Check if headphones are properly connected"
            ]
        case .network:
            return [
                "Check your internet connection",
                "Try switching between Wi-Fi and cellular data",
                "Wait a moment and try again",
                "Check if speech recognition services are available in your region"
            ]
        case .authentication:
            return [
                "Verify API credentials in app settings",
                "Contact support if credentials are correct",
                "Check if your API quota has been exceeded"
            ]
        case .permissions:
            return [
                "Go to Settings > Privacy & Security > Microphone",
                "Enable microphone access for HinglishWispr",
                "Restart the app after enabling permissions"
            ]
        case .configuration:
            return [
                "Check app configuration settings",
                "Try resetting app settings to defaults",
                "Contact support if issue persists"
            ]
        case .recognition, .timeout:
            return [
                "Speak more clearly and closer to the microphone",
                "Reduce background noise",
                "Try again in a quieter environment",
                "Check your internet connection speed"
            ]
        case .unknown:
            return [
                "Restart the app",
                "Check for app updates",
                "Contact support if problem continues"
            ]
        }
    }
    
    private func shouldSuppressDuplicateError(_ error: UserFriendlyError) -> Bool {
        let errorKey = error.userMessage
        
        if let lastTime = lastErrorTime[errorKey] {
            let timeSinceLastError = Date().timeIntervalSince(lastTime)
            if timeSinceLastError < Config.duplicateErrorCooldown {
                return true
            }
        }
        
        return false
    }
    
    private func isErrorRateLimited() -> Bool {
        let now = Date()
        let windowStart = now.addingTimeInterval(-Config.errorRateLimitWindow)
        
        let recentErrors = errorHistory.filter { $0.timestamp > windowStart }
        return recentErrors.count >= Config.maxErrorsInWindow
    }
    
    private func updateErrorTracking(_ error: UserFriendlyError) {
        let errorKey = error.userMessage
        errorCounts[errorKey] = (errorCounts[errorKey] ?? 0) + 1
        lastErrorTime[errorKey] = Date()
    }
    
    private func addToErrorHistory(_ event: ErrorEvent) {
        errorHistory.append(event)
        
        // Keep history size manageable
        if errorHistory.count > maxErrorHistorySize {
            errorHistory.removeFirst(errorHistory.count - maxErrorHistorySize)
        }
    }
    
    private func generateUserSuggestion(for error: UserFriendlyError) -> String? {
        let errorCount = errorCounts[error.userMessage] ?? 0
        
        switch error.category {
        case .audio:
            if errorCount > 2 {
                return "🎤 Multiple audio issues detected. Consider restarting your device or checking microphone hardware."
            }
        case .network:
            if errorCount > 3 {
                return "🌐 Frequent network issues. Try using a different internet connection."
            }
        case .recognition:
            if errorCount > 5 {
                return "🗣️ Speech recognition having trouble. Try speaking more slowly and clearly."
            }
        default:
            break
        }
        
        return nil
    }
    
    private func logError(_ event: ErrorEvent, suppressed: Bool = false, rateLimited: Bool = false) {
        if suppressed {
            print("🔇 [Error] Suppressed duplicate: \(event.error.userMessage)")
        } else if rateLimited {
            print("🚦 [Error] Rate limited: \(event.error.userMessage)")
        } else {
            print("⚠️ [Error] \(event.error.severity.emoji) \(event.error.category.rawValue.uppercased()): \(event.error.userMessage)")
            if !event.error.technicalDetails.isEmpty {
                print("   Technical: \(event.error.technicalDetails.replacingOccurrences(of: "\n", with: " | "))")
            }
        }
    }
}

// MARK: - Supporting Types

struct ErrorContext {
    let component: String
    let operation: String
    let additionalInfo: [String: Any]
    
    init(component: String = "Unknown", operation: String = "Unknown", additionalInfo: [String: Any] = [:]) {
        self.component = component
        self.operation = operation
        self.additionalInfo = additionalInfo
    }
}

struct UserFriendlyError: Identifiable, Equatable {
    let id: UUID
    let category: ErrorCategory
    let severity: ErrorSeverity
    let userMessage: String
    let technicalDetails: String
    let suggestedActions: [String]
    let originalError: Error
    let timestamp: Date
    
    static func == (lhs: UserFriendlyError, rhs: UserFriendlyError) -> Bool {
        return lhs.id == rhs.id
    }
}

struct ErrorEvent {
    let error: UserFriendlyError
    let context: ErrorContext
    let timestamp: Date
    
    init(error: UserFriendlyError, context: ErrorContext) {
        self.error = error
        self.context = context
        self.timestamp = Date()
    }
}

enum ErrorCategory: String, CaseIterable {
    case audio = "audio"
    case network = "network"
    case authentication = "authentication"
    case permissions = "permissions"
    case configuration = "configuration"
    case recognition = "recognition"
    case timeout = "timeout"
    case unknown = "unknown"
}

enum ErrorSeverity: String, CaseIterable {
    case low = "low"
    case medium = "medium"
    case high = "high"
    case critical = "critical"
    
    var emoji: String {
        switch self {
        case .low: return "🟡"
        case .medium: return "🟠"
        case .high: return "🔴"
        case .critical: return "🚨"
        }
    }
}

struct ErrorStatistics {
    let totalErrors: Int
    let recentErrors: Int
    let errorsByType: [ErrorCategory: Int]
    let mostCommonError: String?
    let lastErrorTime: Date?
}