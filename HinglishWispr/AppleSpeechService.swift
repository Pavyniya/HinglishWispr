//
//  AppleSpeechService.swift
//  HinglishWispr
//
//  Streaming speech recognition via Apple's SFSpeechRecognizer with partial results
//

import Foundation
import Speech
import AVFoundation

class AppleSpeechService: NSObject, SpeechProvider {
    // MARK: - SpeechProvider Protocol Properties
    var providerType: SpeechProviderType { .apple }
    var isAvailable: Bool { SFSpeechRecognizer.authorizationStatus() == .authorized }
    var supportedLanguages: [SupportedLanguage] { [.hindi, .english, .hinglish] }
    var isRecognizing: Bool { task != nil && !task!.isCancelled }
    
    // MARK: - Private Properties
    private var speechRecognizer: SFSpeechRecognizer?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private let audioEngine = AVAudioEngine()
    
    private var partialResultCallback: ((String) -> Void)?
    private var finalResultCallback: ((TranscriptionResult) -> Void)?
    private var errorCallback: ((SpeechProviderError) -> Void)?
    private var currentConfig: RecognitionConfig?
    
    // MARK: - SpeechProvider Protocol Methods
    func configure(config: RecognitionConfig) throws {
        self.currentConfig = config
        let locale = Locale(identifier: config.language.appleLocaleIdentifier)
        self.speechRecognizer = SFSpeechRecognizer(locale: locale)
        
        guard speechRecognizer?.isAvailable == true else {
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
        
        // Request authorization
        SFSpeechRecognizer.requestAuthorization { status in
            DispatchQueue.main.async {
                switch status {
                case .authorized:
                    self.beginSession()
                case .denied, .restricted, .notDetermined:
                    onError(.permissionDenied)
                @unknown default:
                    onError(.serviceUnavailable)
                }
            }
        }
    }
    
    func stopContinuousRecognition() {
        request?.endAudio()
        task?.cancel()
        task = nil
        request = nil
        if audioEngine.isRunning {
            audioEngine.stop()
            audioEngine.inputNode.removeTap(onBus: 0)
        }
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
        // Apple's SFSpeechRecognizer manages its own audio capture
        // This method is not applicable for Apple's speech service
        completion(.failure(.processingError("Apple Speech Service manages its own audio capture")))
    }
    
    func recognizeAudio(
        data: Data,
        config: RecognitionConfig,
        completion: @escaping (Result<TranscriptionResult, SpeechProviderError>) -> Void
    ) {
        // For single-shot recognition, we'd need to use different Apple APIs
        // For now, return an error indicating this is not supported
        completion(.failure(.processingError("Single-shot audio recognition not supported by Apple provider")))
    }
    
    // MARK: - Private Methods
    private func beginSession() {
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        request = req
        
        let input = audioEngine.inputNode
        let format = input.inputFormat(forBus: 0)
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            self?.request?.append(buffer)
        }
        
        audioEngine.prepare()
        do {
            try audioEngine.start()
        } catch {
            errorCallback?(.processingError("Failed to start audio engine: \(error.localizedDescription)"))
            return
        }
        
        task = speechRecognizer?.recognitionTask(with: req) { [weak self] result, error in
            guard let self = self else { return }
            
            if let error = error {
                self.errorCallback?(.networkError(error))
                return
            }
            
            guard let result = result else { return }
            let text = result.bestTranscription.formattedString
            
            if result.isFinal {
                let transcriptionResult = TranscriptionResult(
                    text: text,
                    confidence: 1.0, // Apple doesn't provide confidence scores
                    isFinal: true,
                    languageDetected: self.currentConfig?.language ?? .hindi,
                    timestamp: Date(),
                    provider: .apple,
                    alternatives: [],
                    wordTimestamps: []
                )
                self.finalResultCallback?(transcriptionResult)
            } else {
                self.partialResultCallback?(text)
            }
        }
    }
}
