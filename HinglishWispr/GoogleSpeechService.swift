//
//  GoogleSpeechService.swift
//  HinglishWispr
//
//  Created on 19/09/2025
//  Real-time voice dictation for Hindi, Hinglish, and Punjabi speech
//

import Foundation

/// Google Cloud Speech-to-Text service implementation
class GoogleSpeechService: SpeechProvider {
    
    // MARK: - SpeechProvider Protocol Properties
    var providerType: SpeechProviderType { return .google }
    var isAvailable: Bool { 
        return !config.googleCloudAPIKey.isEmpty && config.googleCloudAPIKey != "YOUR_GOOGLE_CLOUD_API_KEY_HERE"
    }
    var supportedLanguages: [SupportedLanguage] { 
        return [.hindi, .english, .hinglish, .punjabi]
    }
    var isRecognizing: Bool { 
        return recognitionStream?.isStreaming == true
    }
    
    // MARK: - Private Properties
    private let config = EnvironmentConfig.shared
    private var recognitionStream: GoogleSpeechStream?
    private var currentConfig: RecognitionConfig?
    
    // Callback handlers
    private var partialResultCallback: ((String) -> Void)?
    private var finalResultCallback: ((TranscriptionResult) -> Void)?
    private var errorCallback: ((SpeechProviderError) -> Void)?
    
    // Network configuration
    private lazy var urlSession: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = config.networkTimeoutSeconds
        configuration.timeoutIntervalForResource = config.networkTimeoutSeconds * 2
        return URLSession(configuration: configuration)
    }()
    
    // MARK: - Initialization
    init() {
        validateConfiguration()
    }
    
    // MARK: - SpeechProvider Protocol Methods
    
    func configure(config: RecognitionConfig) throws {
        self.currentConfig = config
        
        // Validate that we support the requested language
        guard supportedLanguages.contains(config.language) else {
            throw SpeechProviderError.unsupportedLanguage
        }
        
        // Validate API configuration
        guard isAvailable else {
            throw SpeechProviderError.serviceUnavailable
        }
    }
    
    func startContinuousRecognition(
        config: RecognitionConfig,
        onPartialResult: @escaping (String) -> Void,
        onFinalResult: @escaping (TranscriptionResult) -> Void,
        onError: @escaping (SpeechProviderError) -> Void
    ) {
        self.partialResultCallback = onPartialResult
        self.finalResultCallback = onFinalResult
        self.errorCallback = onError
        
        do {
            try configure(config: config)
        } catch {
            onError(error as? SpeechProviderError ?? .processingError("Configuration failed"))
            return
        }
        
        guard !self.config.googleCloudAPIKey.isEmpty && self.config.googleCloudAPIKey != "YOUR_GOOGLE_CLOUD_API_KEY_HERE" else {
            // Demo mode - simulate successful start for testing
            print("🔄 Google Speech Service: Running in demo mode (no API key configured)")
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                onPartialResult("Demo mode: Ready for \(config.language.displayName) recognition")
            }
            return
        }
        
        print("✅ Google Speech Service: Initializing with API key \(self.config.googleCloudAPIKey.prefix(8))... for \(config.language.displayName)")
        
        initializeStreamingRecognition()
    }
    
    func stopContinuousRecognition() {
        recognitionStream?.stop()
        recognitionStream = nil
        partialResultCallback = nil
        finalResultCallback = nil
        errorCallback = nil
    }
    
    func processAudio(
        data: Data,
        config: RecognitionConfig,
        isLast: Bool,
        completion: @escaping (Result<TranscriptionResult, SpeechProviderError>) -> Void
    ) {
        guard !self.config.googleCloudAPIKey.isEmpty && self.config.googleCloudAPIKey != "YOUR_GOOGLE_CLOUD_API_KEY_HERE" else {
            // Demo mode - simulate transcription
            let demoTexts = [
                "Hello, this is a demo transcription",
                "नमस्ते, यह एक डेमो ट्रांसक्रिप्शन है",
                "Demo: Voice recognition working",
                "Testing microphone input",
                "Audio levels detected"
            ]
            let randomText = demoTexts.randomElement() ?? "Demo transcription"
            let result = TranscriptionResult(
                text: randomText,
                confidence: 0.95,
                isFinal: isLast,
                languageDetected: config.language,
                timestamp: Date(),
                provider: .google,
                alternatives: [],
                wordTimestamps: []
            )
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                completion(.success(result))
            }
            return
        }
        
        guard let stream = recognitionStream else {
            completion(.failure(.serviceUnavailable))
            return
        }
        
        stream.sendAudioChunk(data, isLast: isLast, config: config) { result in
            completion(result)
        }
    }
    
    func recognizeAudio(
        data: Data,
        config: RecognitionConfig,
        completion: @escaping (Result<TranscriptionResult, SpeechProviderError>) -> Void
    ) {
        // For single-shot recognition, process the entire audio at once
        processAudio(data: data, config: config, isLast: true, completion: completion)
    }
    
    // MARK: - Private Methods
    
    private func validateConfiguration() {
        if config.googleCloudAPIKey.isEmpty {
            print("⚠️ Google Cloud API key not configured")
        }
        
        if config.googleCloudProjectID.isEmpty {
            print("⚠️ Google Cloud Project ID not configured")
        }
    }
    
    private func initializeStreamingRecognition() {
        guard let currentConfig = currentConfig else {
            errorCallback?(.processingError("No configuration available"))
            return
        }
        
        recognitionStream = GoogleSpeechStream(
            apiKey: config.googleCloudAPIKey,
            projectId: config.googleCloudProjectID,
            config: currentConfig,
            urlSession: urlSession
        )
        
        recognitionStream?.start(
            onPartialResult: partialResultCallback ?? { _ in },
            onFinalResult: finalResultCallback ?? { _ in },
            onError: errorCallback ?? { _ in }
        )
    }
}

// MARK: - Google Speech Stream Handler

/// Handles streaming communication with Google Cloud Speech-to-Text API
class GoogleSpeechStream {
    
    // MARK: - Properties
    private let apiKey: String
    private let projectId: String
    private let config: RecognitionConfig
    private let urlSession: URLSession
    
    private var streamingTask: URLSessionWebSocketTask?
    private(set) var isStreaming = false
    
    // Callback handlers
    private var partialResultCallback: ((String) -> Void)?
    private var finalResultCallback: ((TranscriptionResult) -> Void)?
    private var errorCallback: ((SpeechProviderError) -> Void)?
    
    // Audio buffering for non-streaming fallback
    private var audioBuffer = Data()
    private let maxBufferSize = 1024 * 1024 // 1MB buffer
    
    // MARK: - Initialization
    init(apiKey: String, projectId: String, config: RecognitionConfig, urlSession: URLSession) {
        self.apiKey = apiKey
        self.projectId = projectId
        self.config = config
        self.urlSession = urlSession
    }
    
    // MARK: - Public Methods
    
    func start(
        onPartialResult: @escaping (String) -> Void,
        onFinalResult: @escaping (TranscriptionResult) -> Void,
        onError: @escaping (SpeechProviderError) -> Void
    ) {
        self.partialResultCallback = onPartialResult
        self.finalResultCallback = onFinalResult
        self.errorCallback = onError
        
        // For now, we'll use the REST API instead of gRPC streaming
        // In a production app, you'd want to implement proper gRPC streaming
        startRESTBasedRecognition()
    }
    
    func sendAudioChunk(
        _ data: Data,
        isLast: Bool,
        config: RecognitionConfig,
        completion: @escaping (Result<TranscriptionResult, SpeechProviderError>) -> Void
    ) {
        guard isStreaming else {
            // Buffer audio for batch processing
            appendToBuffer(data)
            let emptyResult = TranscriptionResult(
                text: "",
                confidence: 0.0,
                isFinal: false,
                languageDetected: config.language,
                timestamp: Date(),
                provider: .google,
                alternatives: [],
                wordTimestamps: []
            )
            completion(.success(emptyResult))
            return
        }
        
        // In a real streaming implementation, you'd send this to the WebSocket
        appendToBuffer(data)
        
        // For demonstration, we'll process buffered audio periodically
        if audioBuffer.count >= 32000 || isLast { // ~2 seconds of audio or final chunk
            processBufferedAudio(isLast: isLast, config: config, completion: completion)
        } else {
            let emptyResult = TranscriptionResult(
                text: "",
                confidence: 0.0,
                isFinal: false,
                languageDetected: config.language,
                timestamp: Date(),
                provider: .google,
                alternatives: [],
                wordTimestamps: []
            )
            completion(.success(emptyResult))
        }
    }
    
    func stop() {
        isStreaming = false
        
        // Process any remaining audio
        if !audioBuffer.isEmpty && partialResultCallback != nil {
            // Create a dummy config for final processing
            let dummyConfig = RecognitionConfig(
                language: .english,
                sampleRateHertz: 16000,
                audioChannelCount: 1,
                enableAutomaticPunctuation: true,
                enableWordTimeOffsets: false,
                enableWordConfidence: false,
                maxAlternatives: 1,
                profanityFilter: false,
                enableVoiceActivityDetection: false
            )
            processBufferedAudio(isLast: true, config: dummyConfig) { _ in
                // Final processing complete
            }
        }
        
        streamingTask?.cancel()
        streamingTask = nil
        partialResultCallback = nil
        finalResultCallback = nil
        errorCallback = nil
    }
    
    // MARK: - Private Methods
    
    private func startRESTBasedRecognition() {
        isStreaming = true
        audioBuffer.removeAll()
    }
    
    private func appendToBuffer(_ data: Data) {
        audioBuffer.append(data)
        
        // Prevent buffer overflow
        if audioBuffer.count > maxBufferSize {
            let excessBytes = audioBuffer.count - maxBufferSize
            audioBuffer.removeFirst(excessBytes)
        }
    }
    
    private func processBufferedAudio(
        isLast: Bool,
        config: RecognitionConfig,
        completion: @escaping (Result<TranscriptionResult, SpeechProviderError>) -> Void
    ) {
        let audioToProcess = audioBuffer
        audioBuffer.removeAll()
        
        performSpeechRecognition(with: audioToProcess, config: config, isLast: isLast, completion: completion)
    }
    
    private func performSpeechRecognition(
        with audioData: Data,
        config: RecognitionConfig,
        isLast: Bool,
        attempt: Int = 1,
        completion: @escaping (Result<TranscriptionResult, SpeechProviderError>) -> Void
    ) {
        guard !audioData.isEmpty else {
            let emptyResult = TranscriptionResult(
                text: "",
                confidence: 0.0,
                isFinal: isLast,
                languageDetected: config.language,
                timestamp: Date(),
                provider: .google,
                alternatives: [],
                wordTimestamps: []
            )
            completion(.success(emptyResult))
            return
        }
        
        // Create WAV file from PCM data
        let wavData = AudioUtils.createWAVFile(
            from: audioData,
            format: AudioFormat.speechOptimized
        )
        
        // Prepare the API request
        let base64Audio = wavData.base64EncodedString()
        
        let requestBody: [String: Any] = [
            "config": [
                "encoding": "LINEAR16", // 16-bit PCM format
                "sampleRateHertz": config.sampleRateHertz,
                "languageCode": config.language.googleLanguageCode,
                "enableAutomaticPunctuation": config.enableAutomaticPunctuation,
                "maxAlternatives": config.maxAlternatives,
                "profanityFilter": config.profanityFilter
            ],
            "audio": [
                "content": base64Audio
            ]
        ]
        
        // Create the request
        guard let url = URL(string: "https://speech.googleapis.com/v1/speech:recognize?key=\(apiKey)") else {
            completion(.failure(.processingError("Invalid API URL")))
            return
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        do {
            request.httpBody = try JSONSerialization.data(withJSONObject: requestBody)
        } catch {
            completion(.failure(.networkError(error)))
            return
        }
        
        // Perform the request
        urlSession.dataTask(with: request) { [weak self] data, response, error in
            DispatchQueue.main.async {
                self?.handleRecognitionResponseWithRetry(
                    data: data,
                    response: response,
                    error: error,
                    originalAudio: audioData,
                    config: config,
                    isLast: isLast,
                    attempt: attempt,
                    completion: completion
                )
            }
        }.resume()
    }

    private func handleRecognitionResponseWithRetry(
        data: Data?,
        response: URLResponse?,
        error: Error?,
        originalAudio: Data,
        config: RecognitionConfig,
        isLast: Bool,
        attempt: Int,
        completion: @escaping (Result<TranscriptionResult, SpeechProviderError>) -> Void
    ) {
        if let error = error {
            if shouldRetry(error: error, status: nil, attempt: attempt) {
                scheduleRetry(attempt: attempt) {
                    self.performSpeechRecognition(with: originalAudio, config: config, isLast: isLast, attempt: attempt + 1, completion: completion)
                }
                return
            }
            completion(.failure(.networkError(error)))
            return
        }
        
        guard let http = response as? HTTPURLResponse else {
            if shouldRetry(error: nil, status: nil, attempt: attempt) {
                scheduleRetry(attempt: attempt) {
                    self.performSpeechRecognition(with: originalAudio, config: config, isLast: isLast, attempt: attempt + 1, completion: completion)
                }
                return
            }
            completion(.failure(.serviceUnavailable))
            return
        }
        
        if !(200...299).contains(http.statusCode) {
            if shouldRetry(error: nil, status: http.statusCode, attempt: attempt) {
                scheduleRetry(attempt: attempt) {
                    self.performSpeechRecognition(with: originalAudio, config: config, isLast: isLast, attempt: attempt + 1, completion: completion)
                }
                return
            }
            // Fall back to original handler for final decision/logging
            handleRecognitionResponse(data: data, response: response, error: nil, config: config, isLast: isLast, completion: completion)
            return
        }
        
        handleRecognitionResponse(data: data, response: response, error: nil, config: config, isLast: isLast, completion: completion)
    }

    private func shouldRetry(error: Error?, status: Int?, attempt: Int) -> Bool {
        if attempt >= EnvironmentConfig.shared.maxRetryAttempts { return false }
        if let urlError = error as? URLError {
            switch urlError.code {
            case .timedOut, .networkConnectionLost, .cannotFindHost, .cannotConnectToHost, .notConnectedToInternet:
                return true
            default:
                break
            }
        }
        if let status = status {
            if status == 408 || status == 429 || (500...599).contains(status) { return true }
            if status == 401 || status == 403 { return false }
        }
        return false
    }

    private func scheduleRetry(attempt: Int, block: @escaping () -> Void) {
        let base = EnvironmentConfig.shared.retryDelaySeconds
        let delay = base * pow(2.0, Double(attempt - 1))
        let jitter = Double.random(in: 0...0.5)
        let total = delay + jitter
        print("⏳ [GoogleSpeech] Retrying in \(String(format: "%.2f", total))s (attempt \(attempt + 1))")
        DispatchQueue.main.asyncAfter(deadline: .now() + total) {
            block()
        }
    }
    
    private func handleRecognitionResponse(
        data: Data?,
        response: URLResponse?,
        error: Error?,
        config: RecognitionConfig,
        isLast: Bool,
        completion: @escaping (Result<TranscriptionResult, SpeechProviderError>) -> Void
    ) {
        if let error = error {
            completion(.failure(.networkError(error)))
            return
        }
        
        guard let httpResponse = response as? HTTPURLResponse else {
            completion(.failure(.serviceUnavailable))
            return
        }
        
        guard let data = data else {
            completion(.failure(.networkError(NSError(domain: "GoogleSpeechService", code: -1, userInfo: [NSLocalizedDescriptionKey: "No data received"]))))
            return
        }
        
        switch httpResponse.statusCode {
        case 200...299:
            parseSuccessResponse(data: data, config: config, isLast: isLast, completion: completion)
            
        case 400:
            let errorMessage = String(data: data, encoding: .utf8) ?? "Invalid configuration"
            print("🔥 Google API configuration error: \(errorMessage)")
            completion(.failure(.processingError("Invalid configuration: \(errorMessage)")))
            
        case 401, 403:
            let errorMessage = String(data: data, encoding: .utf8) ?? "Authentication failed"
            print("🔥 Google API authentication error: \(errorMessage)")
            print("📝 API Key: \(apiKey.prefix(8))...")
            completion(.failure(.permissionDenied))
            
        case 429:
            completion(.failure(.serviceUnavailable))
            
        default:
            let errorMessage = String(data: data, encoding: .utf8) ?? "Unknown error"
            completion(.failure(.serviceUnavailable))
            
            if EnvironmentConfig.shared.enableDebugLogging {
                print("Google Speech API Error (\(httpResponse.statusCode)): \(errorMessage)")
            }
        }
    }
    
    private func parseSuccessResponse(
        data: Data,
        config: RecognitionConfig,
        isLast: Bool,
        completion: @escaping (Result<TranscriptionResult, SpeechProviderError>) -> Void
    ) {
        do {
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                completion(.failure(.networkError(NSError(domain: "GoogleSpeechService", code: -2, userInfo: [NSLocalizedDescriptionKey: "Invalid JSON response"]))))
                return
            }
            
            // Parse Google Speech API response
            if let results = json["results"] as? [[String: Any]],
               let firstResult = results.first,
               let alternatives = firstResult["alternatives"] as? [[String: Any]],
               let firstAlternative = alternatives.first,
               let transcript = firstAlternative["transcript"] as? String {
                
                // Clean up the transcript
                let cleanedTranscript = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
                
                // Extract confidence if available
                let confidence = firstAlternative["confidence"] as? Double ?? 0.95
                
                // Create transcription result
                let result = TranscriptionResult(
                    text: cleanedTranscript,
                    confidence: Float(confidence),
                    isFinal: isLast,
                    languageDetected: config.language,
                    timestamp: Date(),
                    provider: .google,
                    alternatives: [], // Could parse other alternatives here
                    wordTimestamps: [] // Could parse word timings here if enabled
                )
                
                completion(.success(result))
                
                // Also trigger callbacks if available
                if isLast {
                    finalResultCallback?(result)
                } else {
                    partialResultCallback?(cleanedTranscript)
                }
                
            } else {
                // No speech detected or empty result
                let emptyResult = TranscriptionResult(
                    text: "",
                    confidence: 0.0,
                    isFinal: isLast,
                    languageDetected: config.language,
                    timestamp: Date(),
                    provider: .google,
                    alternatives: [],
                    wordTimestamps: []
                )
                completion(.success(emptyResult))
            }
            
        } catch {
            completion(.failure(.networkError(error)))
        }
    }
}

// MARK: - Google Speech API Models

/// Configuration for Google Speech API requests
private struct GoogleSpeechConfig {
    let encoding: String
    let sampleRateHertz: Int
    let languageCode: String
    let enableAutomaticPunctuation: Bool
    let maxAlternatives: Int
    let profanityFilter: Bool
    let enableWordTimeOffsets: Bool
    
    init(from config: RecognitionConfig) {
        self.encoding = "LINEAR16" // 16-bit PCM
        self.sampleRateHertz = config.sampleRateHertz
        self.languageCode = config.language.googleLanguageCode
        self.enableAutomaticPunctuation = config.enableAutomaticPunctuation
        self.maxAlternatives = config.maxAlternatives
        self.profanityFilter = config.profanityFilter
        self.enableWordTimeOffsets = config.enableWordTimeOffsets
    }
    
    func toDictionary() -> [String: Any] {
        return [
            "encoding": encoding,
            "sampleRateHertz": sampleRateHertz,
            "languageCode": languageCode,
            "enableAutomaticPunctuation": enableAutomaticPunctuation,
            "maxAlternatives": maxAlternatives,
            "profanityFilter": profanityFilter,
            "enableWordTimeOffsets": enableWordTimeOffsets
        ]
    }
}
