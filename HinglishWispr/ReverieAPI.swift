//
//  ReverieAPI.swift
//  HinglishWispr
//
//  Created on 19/09/2025
//  Real-time voice dictation for Hindi, Hinglish, and Punjabi speech
//

import Foundation

/// Reverie Language Technologies API service implementation
class ReverieAPI: SpeechProvider {
    
    // MARK: - SpeechProvider Protocol Properties
    var providerType: SpeechProviderType { return .reverie }
    
    var isAvailable: Bool {
        return !config.reverieAPIKey.isEmpty && config.reverieAPIKey != "YOUR_REVERIE_API_KEY_HERE" &&
               !config.reverieAppID.isEmpty && config.reverieAppID != "YOUR_REVERIE_APP_ID_HERE"
    }
    
    var supportedLanguages: [SupportedLanguage] {
        return [.hindi, .hinglish, .punjabi, .english] // Languages supported by Reverie
    }
    
    var isRecognizing: Bool {
        return bufferTimer != nil && isAuthenticated
    }
    
    // MARK: - Private Properties
    private let config = EnvironmentConfig.shared
    private var isAuthenticated = false
    private var currentLanguage: SupportedLanguage = .hinglish
    private var currentConfig: RecognitionConfig?
    
    // Configure URLSession with better timeout and retry settings
    private lazy var urlSession: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 30.0
        configuration.timeoutIntervalForResource = 60.0
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: configuration)
    }()
    
    // Audio buffering for batch processing
    private var audioBuffer = Data()
    private let maxBufferSize = 2 * 1024 * 1024 // 2MB buffer
    private var bufferTimer: Timer?
    private let processingInterval: TimeInterval = 3.0 // Process every 3 seconds
    
    // Protocol callback properties
    private var onPartialResult: ((String) -> Void)?
    private var onFinalResult: ((TranscriptionResult) -> Void)?
    private var onError: ((SpeechProviderError) -> Void)?
    
    // Recognition completion callback (for legacy methods)
    private var recognitionCompletion: ((Result<String, Error>) -> Void)?
    
    // MARK: - Initialization
    init() {
        validateConfiguration()
    }
    
    // MARK: - SpeechProvider Protocol Implementation
    
    func configure(config: RecognitionConfig) throws {
        self.currentConfig = config
        self.currentLanguage = config.language
        
        // Validate that the language is supported
        guard supportsLanguage(config.language) else {
            throw SpeechProviderError.unsupportedLanguage
        }
        
        // Validate API credentials
        guard isAvailable else {
            throw SpeechProviderError.invalidConfiguration
        }
        
        print("✅ Reverie API: Configured for \(config.language.displayName)")
    }
    
    func startContinuousRecognition(
        config: RecognitionConfig,
        onPartialResult: @escaping (String) -> Void,
        onFinalResult: @escaping (TranscriptionResult) -> Void,
        onError: @escaping (SpeechProviderError) -> Void
    ) {
        self.currentConfig = config
        self.currentLanguage = config.language
        self.onPartialResult = onPartialResult
        self.onFinalResult = onFinalResult
        self.onError = onError
        
        guard isAvailable else {
            onError(.invalidConfiguration)
            return
        }
        
        print("✅ Reverie API: Starting continuous recognition for \(config.language.displayName)")
        
        // Reset audio buffer
        audioBuffer.removeAll()
        
        // Start authentication
        authenticateWithReverie { [weak self] success in
            if success {
                self?.startBufferTimer()
            } else {
                onError(.authenticationFailed)
            }
        }
    }
    
    func stopContinuousRecognition() {
        bufferTimer?.invalidate()
        bufferTimer = nil
        
        // Process any remaining audio
        if !audioBuffer.isEmpty {
            processBufferedAudio { _ in
                // Final processing complete
            }
        }
        
        // Clear callbacks and state
        onPartialResult = nil
        onFinalResult = nil
        onError = nil
        recognitionCompletion = nil
        isAuthenticated = false
        audioBuffer.removeAll()
        
        print("🛑 Reverie API: Stopped continuous recognition")
    }
    
    func processAudio(
        data: Data,
        config: RecognitionConfig,
        isLast: Bool,
        completion: @escaping (Result<TranscriptionResult, SpeechProviderError>) -> Void
    ) {
        self.currentConfig = config
        self.currentLanguage = config.language
        
        guard isAvailable else {
            completion(.failure(.invalidConfiguration))
            return
        }
        
        // Add to buffer
        appendToBuffer(data)
        
        // If this is the last chunk, process immediately
        if isLast {
            processBufferedAudioForResult { result in
                completion(result)
            }
        } else {
            // Return empty result for non-final chunks (Reverie doesn't support streaming)
            let emptyResult = TranscriptionResult(
                text: "",
                confidence: 0.0,
                isFinal: false,
                provider: .reverie
            )
            completion(.success(emptyResult))
        }
    }
    
    func recognizeAudio(
        data: Data,
        config: RecognitionConfig,
        completion: @escaping (Result<TranscriptionResult, SpeechProviderError>) -> Void
    ) {
        self.currentConfig = config
        self.currentLanguage = config.language
        
        guard isAvailable else {
            completion(.failure(.invalidConfiguration))
            return
        }
        
        guard !data.isEmpty else {
            let emptyResult = TranscriptionResult(
                text: "",
                confidence: 0.0,
                isFinal: true,
                provider: .reverie
            )
            completion(.success(emptyResult))
            return
        }
        
        // Create WAV file from PCM data
        let wavData = AudioUtils.createWAVFile(
            from: data,
            format: AudioFormat.speechOptimized
        )
        
        // Authenticate and process
        authenticateWithReverie { [weak self] success in
            if success {
                self?.uploadAudioForTranscriptionResult(wavData: wavData, completion: completion)
            } else {
                completion(.failure(.authenticationFailed))
            }
        }
    }
    
    // MARK: - Private Methods
    
    private func validateConfiguration() {
        if config.reverieAPIKey.isEmpty {
            print("⚠️ Reverie API key not configured")
        }
        
        if config.reverieAppID.isEmpty {
            print("⚠️ Reverie App ID not configured")
        }
    }
    
    private func authenticateWithReverie(completion: @escaping (Bool) -> Void) {
        // For Reverie API, authentication is handled per-request, not separately
        // Set authentication as successful to proceed with audio uploads
        print("🔐 [ReverieAPI] Using per-request authentication (no separate auth needed)")
        
        DispatchQueue.main.async {
            self.isAuthenticated = true
            print("✅ [ReverieAPI] Authentication ready")
            completion(true)
        }
    }
    
    private func appendToBuffer(_ data: Data) {
        audioBuffer.append(data)
        
        // Prevent buffer overflow
        if audioBuffer.count > maxBufferSize {
            let excessBytes = audioBuffer.count - maxBufferSize
            audioBuffer.removeFirst(excessBytes)
        }
    }
    
    private func startBufferTimer() {
        bufferTimer?.invalidate()
        bufferTimer = Timer.scheduledTimer(withTimeInterval: processingInterval, repeats: true) { [weak self] _ in
            self?.processBufferedAudioIfNeeded()
        }
    }
    
    private func processBufferedAudioIfNeeded() {
        guard !audioBuffer.isEmpty else { return }
        
        // Process if buffer has enough data (at least 1 second of audio)
        let minimumBufferSize = config.audioSampleRate * (config.audioBitDepth / 8) * config.audioChannels
        
        if audioBuffer.count >= minimumBufferSize {
            processBufferedAudio { [weak self] result in
                // Handle both legacy callback and new protocol callbacks
                self?.recognitionCompletion?(result)
                
                // Convert result for new protocol callbacks
                if let onFinalResult = self?.onFinalResult {
                    switch result {
                    case .success(let text):
                        let transcriptionResult = TranscriptionResult(
                            text: text,
                            confidence: 0.8, // Default confidence for Reverie
                            isFinal: true,
                            provider: .reverie
                        )
                        onFinalResult(transcriptionResult)
                    case .failure(let error):
                        if let speechError = error as? SpeechProviderError {
                            self?.onError?(speechError)
                        } else {
                            self?.onError?(.processingError(error.localizedDescription))
                        }
                    }
                }
            }
        }
    }
    
    private func processBufferedAudio(completion: @escaping (Result<String, Error>) -> Void) {
        let audioToProcess = audioBuffer
        audioBuffer.removeAll()
        
        recognizeAudio(audioData: audioToProcess, completion: completion)
    }
    
    private func recognizeAudio(audioData: Data, completion: @escaping (Result<String, Error>) -> Void) {
        guard !audioData.isEmpty else {
            completion(.success(""))
            return
        }
        
        // Create WAV file from PCM data
        let wavData = AudioUtils.createWAVFile(
            from: audioData,
            format: AudioFormat.speechOptimized
        )
        
        // Upload to Reverie API
        uploadAudioForRecognition(wavData: wavData, completion: completion)
    }
    
    private func processBufferedAudioForResult(completion: @escaping (Result<TranscriptionResult, SpeechProviderError>) -> Void) {
        let audioToProcess = audioBuffer
        audioBuffer.removeAll()
        
        guard !audioToProcess.isEmpty else {
            let emptyResult = TranscriptionResult(
                text: "",
                confidence: 0.0,
                isFinal: true,
                provider: .reverie
            )
            completion(.success(emptyResult))
            return
        }
        
        // Create WAV file from PCM data
        let wavData = AudioUtils.createWAVFile(
            from: audioToProcess,
            format: AudioFormat.speechOptimized
        )
        
        // Upload to Reverie API and convert result
        uploadAudioForTranscriptionResult(wavData: wavData, completion: completion)
    }
    
    private func uploadAudioForTranscriptionResult(
        wavData: Data,
        completion: @escaping (Result<TranscriptionResult, SpeechProviderError>) -> Void
    ) {
        // Convert the old uploadAudioForRecognition to return TranscriptionResult
        uploadAudioForRecognition(wavData: wavData) { result in
            switch result {
            case .success(let text):
                let transcriptionResult = TranscriptionResult(
                    text: text,
                    confidence: 0.8, // Default confidence for Reverie
                    isFinal: true,
                    provider: .reverie
                )
                completion(.success(transcriptionResult))
            case .failure(let error):
                if let speechError = error as? SpeechProviderError {
                    completion(.failure(speechError))
                } else {
                    completion(.failure(.processingError(error.localizedDescription)))
                }
            }
        }
    }
    
    private func uploadAudioForRecognition(wavData: Data, attempt: Int = 1, completion: @escaping (Result<String, Error>) -> Void) {
        // Analyze WAV data for compatibility and diagnostic information
        let wavAnalysis = AudioDiagnostic.analyzeWAVData(wavData)
        print("🔬 [ReverieAPI] WAV Analysis:")
        print(wavAnalysis.details)
        
        if !wavAnalysis.isValid {
            print("❌ [ReverieAPI] WAV data is not API-compatible, but proceeding anyway...")
        }
        
        // Use the correct Reverie API endpoint (root URL)
        guard let url = URL(string: "https://revapi.reverieinc.com/") else {
            completion(.failure(SpeechProviderError.invalidConfiguration))
            return
        }
        
        print("📤 [ReverieAPI] Uploading \(wavData.count) bytes of audio data (attempt \(attempt)/\(EnvironmentConfig.shared.maxRetryAttempts))")
        print("📤 [ReverieAPI] Using ROOT endpoint: \(url.absoluteString)")
        
        // Create multipart form data request
        let boundary = "Boundary-\(UUID().uuidString)"
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 30.0  // 30 second timeout for audio uploads
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        
        // Required headers for Reverie API based on documentation
        request.setValue(config.reverieAPIKey, forHTTPHeaderField: "REV-API-KEY")
        request.setValue(config.reverieAppID, forHTTPHeaderField: "REV-APP-ID")
        request.setValue("stt_file", forHTTPHeaderField: "REV-APPNAME")
        
        // API parameters as headers (per documentation)
        request.setValue(currentLanguage.reverieLanguageCode, forHTTPHeaderField: "src_lang")
        request.setValue("generic", forHTTPHeaderField: "domain")
        
        // Redact sensitive values before logging
        var maskedHeaders = request.allHTTPHeaderFields ?? [:]
        for key in maskedHeaders.keys {
            let lower = key.lowercased()
            if lower.contains("key") || lower.contains("token") || lower.contains("secret") || lower.contains("authorization") {
                if let v = maskedHeaders[key] {
                    let prefix = String(v.prefix(4))
                    maskedHeaders[key] = "\(prefix)******"
                }
            }
        }
        print("🔧 [ReverieAPI] Request headers: \(maskedHeaders)")
        
        // Create simple multipart form data body with only the audio file
        let httpBody = createSimpleMultipartBody(
            boundary: boundary,
            audioData: wavData,
            fieldName: "audio_file",  // Exact field name from documentation
            fileName: "audio.wav",
            mimeType: "audio/wav"
        )
        
        request.httpBody = httpBody
        print("📝 [ReverieAPI] Multipart form body size: \(httpBody.count) bytes")
        
        urlSession.dataTask(with: request) { [weak self] data, response, error in
            DispatchQueue.main.async {
                self?.handleRecognitionResponseWithRetry(data: data, response: response, error: error, originalWAV: wavData, attempt: attempt, completion: completion)
            }
        }.resume()
    }

    private func handleRecognitionResponseWithRetry(
        data: Data?,
        response: URLResponse?,
        error: Error?,
        originalWAV: Data,
        attempt: Int,
        completion: @escaping (Result<String, Error>) -> Void
    ) {
        // If transport error, maybe retry
        if let error = error {
            print("❌ [ReverieAPI] Network error: \(error.localizedDescription)")
            if shouldRetry(for: nil, error: error, attempt: attempt) {
                scheduleRetry(attempt: attempt) {
                    self.uploadAudioForRecognition(wavData: originalWAV, attempt: attempt + 1, completion: completion)
                }
                return
            }
            completion(.failure(SpeechProviderError.networkError(error)))
            return
        }
        
        guard let httpResponse = response as? HTTPURLResponse else {
            print("❌ [ReverieAPI] Invalid HTTP response")
            if shouldRetry(for: nil, error: nil, attempt: attempt) {
                scheduleRetry(attempt: attempt) {
                    self.uploadAudioForRecognition(wavData: originalWAV, attempt: attempt + 1, completion: completion)
                }
                return
            }
            completion(.failure(SpeechProviderError.serviceUnavailable))
            return
        }
        
        // Decide on retry for status codes
        if !(200...299).contains(httpResponse.statusCode) {
            print("📥 [ReverieAPI] HTTP Status: \(httpResponse.statusCode)")
            if let data = data, let msg = String(data: data, encoding: .utf8) {
                print("📝 [ReverieAPI] Response data: \(msg)")
            }
            if shouldRetry(for: httpResponse.statusCode, error: nil, attempt: attempt) {
                scheduleRetry(attempt: attempt) {
                    self.uploadAudioForRecognition(wavData: originalWAV, attempt: attempt + 1, completion: completion)
                }
                return
            }
            // fall back to original handler for final failure decisions
            handleRecognitionResponse(data: data, response: response, error: nil, completion: completion)
            return
        }
        
        // Success path — reuse original parser
        handleRecognitionResponse(data: data, response: response, error: nil, completion: completion)
    }

    private func shouldRetry(for statusCode: Int?, error: Error?, attempt: Int) -> Bool {
        if attempt >= EnvironmentConfig.shared.maxRetryAttempts { return false }
        if let urlError = error as? URLError {
            // Retry on transient connection errors
            switch urlError.code {
            case .timedOut, .networkConnectionLost, .cannotFindHost, .cannotConnectToHost, .notConnectedToInternet:
                return true
            default:
                break
            }
        }
        if let status = statusCode {
            // Retry on 408, 429, and 5xx
            if status == 408 || status == 429 || (500...599).contains(status) { return true }
            // Do not retry on auth errors
            if status == 401 || status == 403 { return false }
        }
        return false
    }

    private func scheduleRetry(attempt: Int, block: @escaping () -> Void) {
        let base = EnvironmentConfig.shared.retryDelaySeconds
        let delay = base * pow(2.0, Double(attempt - 1))
        let jitter = Double.random(in: 0...0.5)
        let total = delay + jitter
        print("⏳ [ReverieAPI] Retrying in \(String(format: "%.2f", total))s (attempt \(attempt + 1))")
        DispatchQueue.main.asyncAfter(deadline: .now() + total) {
            block()
        }
    }
    
    private func createSimpleMultipartBody(
        boundary: String,
        audioData: Data,
        fieldName: String,
        fileName: String,
        mimeType: String
    ) -> Data {
        var body = Data()
        let lineBreak = "\r\n"
        
        // Add only the audio file (parameters are in headers per documentation)
        body.append("--\(boundary)\(lineBreak)".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"\(fieldName)\"; filename=\"\(fileName)\"\(lineBreak)".data(using: .utf8)!)
        body.append("Content-Type: \(mimeType)\(lineBreak)\(lineBreak)".data(using: .utf8)!)
        body.append(audioData)
        body.append(lineBreak.data(using: .utf8)!)
        
        // End boundary
        body.append("--\(boundary)--\(lineBreak)".data(using: .utf8)!)
        
        return body
    }
    
    // Keep the old method for backward compatibility
    private func createMultipartBody(
        boundary: String,
        audioData: Data,
        fieldName: String,
        fileName: String,
        mimeType: String
    ) -> Data {
        return createSimpleMultipartBody(
            boundary: boundary,
            audioData: audioData,
            fieldName: fieldName,
            fileName: fileName,
            mimeType: mimeType
        )
    }
    
    private func handleRecognitionResponse(
        data: Data?,
        response: URLResponse?,
        error: Error?,
        completion: @escaping (Result<String, Error>) -> Void
    ) {
        print("📱 [ReverieAPI] Processing recognition response...")
        
        if let error = error {
            print("❌ [ReverieAPI] Network error: \(error.localizedDescription)")
            
            // Check for specific network error types
            if let urlError = error as? URLError {
                switch urlError.code {
                case .networkConnectionLost:
                    print("📡 [ReverieAPI] Network connection lost - attempting retry...")
                case .timedOut:
                    print("⏱️ [ReverieAPI] Request timed out")
                case .notConnectedToInternet:
                    print("🌐 [ReverieAPI] No internet connection")
                default:
                    print("🔌 [ReverieAPI] Network error code: \(urlError.code.rawValue)")
                }
            }
            
            completion(.failure(SpeechProviderError.networkError(error)))
            return
        }
        
        guard let httpResponse = response as? HTTPURLResponse else {
            print("❌ [ReverieAPI] Invalid HTTP response")
            completion(.failure(SpeechProviderError.serviceUnavailable))
            return
        }
        
        print("📥 [ReverieAPI] HTTP Status: \(httpResponse.statusCode)")
        
        guard let data = data else {
            print("❌ [ReverieAPI] No data received in response")
            completion(.failure(SpeechProviderError.networkError(NSError(domain: "ReverieAPI", code: -1, userInfo: [NSLocalizedDescriptionKey: "No data received"]))))
            return
        }
        
        // Log raw response data for debugging
        if let responseString = String(data: data, encoding: .utf8) {
            print("📝 [ReverieAPI] Response data: \(responseString)")
        } else {
            print("📝 [ReverieAPI] Response data: \(data.count) bytes (non-UTF8)")
        }
        
        switch httpResponse.statusCode {
        case 200...299:
            print("✅ [ReverieAPI] Success response, parsing transcription...")
            parseTranscriptionResponse(data: data, completion: completion)
            
        case 400:
            let errorMessage = String(data: data, encoding: .utf8) ?? "Bad Request"
            print("❌ [ReverieAPI] Bad Request (400): \(errorMessage)")
            completion(.failure(SpeechProviderError.invalidConfiguration))
            
        case 401, 403:
            let errorMessage = String(data: data, encoding: .utf8) ?? "Authentication Failed"
            print("❌ [ReverieAPI] Auth Failed (\(httpResponse.statusCode)): \(errorMessage)")
            isAuthenticated = false
            completion(.failure(SpeechProviderError.authenticationFailed))
            
        case 429:
            let errorMessage = String(data: data, encoding: .utf8) ?? "Rate Limited"
            print("❌ [ReverieAPI] Rate Limited (429): \(errorMessage)")
            completion(.failure(SpeechProviderError.quotaExceeded))
            
        default:
            let errorMessage = String(data: data, encoding: .utf8) ?? "Unknown error"
            print("❌ [ReverieAPI] Error (\(httpResponse.statusCode)): \(errorMessage)")
            completion(.failure(SpeechProviderError.serviceUnavailable))
        }
    }
    
    private func parseTranscriptionResponse(data: Data, completion: @escaping (Result<String, Error>) -> Void) {
        print("🔍 [ReverieAPI] Parsing transcription response...")
        
        do {
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                print("❌ [ReverieAPI] Failed to parse JSON response")
                completion(.failure(SpeechProviderError.networkError(NSError(domain: "ReverieAPI", code: -2, userInfo: [NSLocalizedDescriptionKey: "Invalid JSON response"]))))
                return
            }
            
            print("📝 [ReverieAPI] Parsed JSON: \(json)")
            
            // Check if this is the old authentication response format
            if let status = json["status"] as? Int,
               let message = json["message"] as? String,
               status == 200 && message == "user authenticated" {
                print("⚠️ [ReverieAPI] Received authentication response instead of transcription - API integration issue")
                completion(.success("")) // Treat as no speech detected
                return
            }
            
            // Parse the correct Reverie API response format
            var transcript = ""
            
            // Check if this is a successful transcription response
            if let success = json["success"] as? Bool, success == true {
                // Extract transcript from the correct Reverie response format
                if let text = json["text"] as? String {
                    transcript = text
                }
                // Also check display_text field
                else if let displayText = json["display_text"] as? String {
                    transcript = displayText
                }
                
                // Log additional response details for debugging
                if let requestId = json["id"] as? String {
                    print("🏷️ [ReverieAPI] Request ID: \(requestId)")
                }
                if let confidence = json["confidence"] as? Double {
                    print("🎯 [ReverieAPI] Confidence: \(confidence)")
                }
                if let final = json["final"] as? Bool {
                    print("🈁 [ReverieAPI] Final: \(final)")
                }
                if let cause = json["cause"] as? String {
                    print("📝 [ReverieAPI] Cause: \(cause)")
                }
            }
            // Handle error responses
            else if let success = json["success"] as? Bool, success == false {
                print("❌ [ReverieAPI] API returned error response")
                completion(.failure(SpeechProviderError.serviceUnavailable))
                return
            }
            
            print("💬 [ReverieAPI] Extracted transcript: '\(transcript)'")
            
            // Clean up the transcript
            let cleanedTranscript = transcript
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "\\n", with: " ")
                .replacingOccurrences(of: "  ", with: " ") // Remove double spaces
            
            print("🧤 [ReverieAPI] Cleaned transcript: '\(cleanedTranscript)'")
            
            if cleanedTranscript.isEmpty {
                print("🔇 [ReverieAPI] No speech detected")
                completion(.success("")) // No speech detected
            } else {
                print("✅ [ReverieAPI] Returning transcript: '\(cleanedTranscript)'")
                completion(.success(cleanedTranscript))
            }
            
        } catch {
            print("❌ [ReverieAPI] JSON parsing error: \(error.localizedDescription)")
            completion(.failure(SpeechProviderError.networkError(error)))
        }
    }
    
    // MARK: - Cleanup
    func cleanup() {
        stopContinuousRecognition()
        urlSession.invalidateAndCancel()
        print("🧹 Reverie API: Cleaned up resources")
    }
}

// MARK: - Reverie API Models

/// Configuration for Reverie API requests
private struct ReverieConfig {
    let language: String
    let domain: String
    let enablePunctuation: Bool
    let enableInverseTextNormalization: Bool
    
    init(from recognitionConfig: RecognitionConfig) {
        self.language = recognitionConfig.language.reverieLanguageCode
        self.domain = "generic"
        self.enablePunctuation = recognitionConfig.enableAutomaticPunctuation
        self.enableInverseTextNormalization = true
    }
    
    func toFormFields() -> [String: String] {
        return [
            "language": language,
            "domain": domain,
            "enable_punctuation": enablePunctuation ? "true" : "false",
            "enable_inverse_text_normalization": enableInverseTextNormalization ? "true" : "false"
        ]
    }
}

/// Reverie API response models
private struct ReverieResponse {
    let transcript: String
    let confidence: Float?
    let language: String?
    
    init?(from json: [String: Any]) {
        // Try to extract transcript from various possible response formats
        if let text = json["text"] as? String {
            self.transcript = text
        } else if let responseList = json["responseList"] as? [[String: Any]],
                  let firstResponse = responseList.first,
                  let outStrings = firstResponse["outString"] as? [String],
                  let firstTranscript = outStrings.first {
            self.transcript = firstTranscript
        } else {
            return nil
        }
        
        self.confidence = json["confidence"] as? Float
        self.language = json["language"] as? String
    }
}