//
//  SpeechCoordinator.swift
//  HinglishWispr
//
//  Created on 19/09/2025
//  Real-time voice dictation for Hindi, Hinglish, and Punjabi speech
//

import Foundation
import AVFoundation
import Combine
#if os(iOS)
import UIKit
#endif

/// Main coordinator for speech recognition operations
@MainActor
class SpeechCoordinator: ObservableObject {
    
    // MARK: - Published Properties
    @Published var isRecording = false
    @Published var currentTranscription = ""
    @Published var partialTranscription = ""
    @Published var selectedLanguage: SupportedLanguage = .hinglish
    @Published var recognitionError: Error?
    @Published var connectionStatus: ConnectionStatus = .disconnected
    @Published var audioLevel: Float = 0.0
    @Published var recognitionState: RecognitionState = .idle
    
    // MARK: - Private Properties
    private let audioEngine = AVAudioEngine()
    private var audioFormat: AVAudioFormat?
    
    // Optional pre-EQ chain for input conditioning
    private var eqNode: AVAudioUnitEQ?
    private var tapMixerNode: AVAudioMixerNode?
    private var tappedNode: AVAudioNode?
    
    // Speech providers
    private lazy var googleSpeechService = GoogleSpeechService()
    private lazy var reverieAPI = ReverieAPI()
    
    private var currentProvider: SpeechProvider?
    private var fallbackProvider: SpeechProvider?
    
    // Production enhancements
    private let voiceActivityDetector = VoiceActivityDetector()
    private let qualityFilter = TranscriptionQualityFilter()
    private var isVADEnabled: Bool = true
    private var isQualityFilterEnabled: Bool = true
    
    // Audio processing
    private let audioQueue = DispatchQueue(label: "AudioProcessing", qos: .userInitiated)
    private var audioBuffer = Data()
    private let chunkSize: Int
    private var sequenceNumber = 0
    private var lastChunkTime = Date()
    
    // Session management
    private var currentSession: TranscriptionSession?
    private var sessionHistory: [TranscriptionSession] = []
    
    // Configuration
    private let config = EnvironmentConfig.shared
    
    // Cancellables for Combine
    private var cancellables = Set<AnyCancellable>()
    
    // Audio level monitoring
    private var audioLevelTimer: Timer?
    
    // Diagnostic counter
    private var diagnosticCounter: Int = 0
    
    // MARK: - Initialization
    init() {
        self.chunkSize = config.maxAudioChunkSize
        
        // Load production enhancement settings from config
        self.isVADEnabled = config.enableVAD
        self.isQualityFilterEnabled = config.enableQualityFilter
        
        setupAudioFormat()
        setupNotifications()
        loadUserPreferences()
        
        print("🚀 SpeechCoordinator initialized with enhancements:")
        print("   • Voice Activity Detection: \(isVADEnabled ? "Enabled" : "Disabled")")
        print("   • Quality Filtering: \(isQualityFilterEnabled ? "Enabled" : "Disabled")")
        print("   • Audio Level Monitoring: \(config.enableAudioLevelMonitoring ? "Enabled" : "Disabled")")
    }
    
    deinit {
        Task {
            await cleanup()
        }
    }
    
    // MARK: - Public Methods
    
    /// Starts speech recognition for the current language
    func startRecognition() {
        requestPermissions { [weak self] granted in
            if granted {
                self?.startRecognitionWithPermission()
            } else {
                self?.recognitionError = SpeechProviderError.permissionDenied
            }
        }
    }
    
    /// Stops the current recognition session
    func stopRecognition() {
        guard isRecording else { return }
        
        recognitionState = .stopping
        isRecording = false
        
        // Stop audio engine and remove taps
        if let mixer = tapMixerNode {
            mixer.removeTap(onBus: 0)
        }
        audioEngine.inputNode.removeTap(onBus: 0)
        audioEngine.stop()
        
        // Disconnect and detach optional EQ chain
        if let eq = eqNode {
            audioEngine.disconnectNodeOutput(eq)
            audioEngine.detach(eq)
            eqNode = nil
        }
        if let mixer = tapMixerNode {
            audioEngine.disconnectNodeOutput(mixer)
            audioEngine.detach(mixer)
            tapMixerNode = nil
        }
        tappedNode = nil
        
        // Send final audio data
        sendFinalAudioChunk()
        
        // Stop providers
        currentProvider?.stopContinuousRecognition()
        fallbackProvider?.stopContinuousRecognition()
        
        // Clean up session
        currentSession?.endSession()
        if let session = currentSession {
            sessionHistory.append(session)
        }
        currentSession = nil
        
        // Reset state
        recognitionState = .idle
        connectionStatus = .disconnected
        stopAudioLevelMonitoring()
        
        // Save user preferences
        saveUserPreferences()
    }
    
    /// Switches to a new language
    func switchLanguage(to language: SupportedLanguage) {
        let wasRecording = isRecording
        
        if wasRecording {
            stopRecognition()
        }
        
        selectedLanguage = language
        setupProvidersForLanguage(language)
        
        if wasRecording {
            // Add a small delay before restarting
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                self.startRecognition()
            }
        }
    }
    
    /// Quick provider override setter (nil = system default)
    func setProviderOverride(_ type: SpeechProviderType?) {
        let wasRecording = isRecording
        if wasRecording {
            stopRecognition()
        }
        config.setProviderOverride(type, for: selectedLanguage)
        setupProvidersForLanguage(selectedLanguage)
        if wasRecording {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                self.startRecognition()
            }
        }
    }
    
    /// Clears the current transcription
    func clearTranscription() {
        currentTranscription = ""
        partialTranscription = ""
    }
    
    /// Gets transcription statistics
    func getTranscriptionStatistics() -> TranscriptionStatistics {
        var allSessions = sessionHistory
        if let currentSession = currentSession {
            allSessions.append(currentSession)
        }
        return TranscriptionStatistics.from(sessions: allSessions)
    }
    
    // MARK: - Production Enhancement Methods
    
    /// Gets Voice Activity Detection statistics
    func getVADStatistics() -> VADStatistics {
        return voiceActivityDetector.getStatistics()
    }
    
    /// Gets quality filter statistics
    func getQualityStatistics() -> QualityFilterStatistics {
        return qualityFilter.getStatistics()
    }
    
    /// Gets recent filtered transcriptions
    func getRecentTranscriptions(limit: Int = 10) -> [FilteredTranscription] {
        return qualityFilter.getRecentTranscriptions(limit: limit)
    }
    
    /// Resets production enhancement components
    func resetEnhancements() {
        voiceActivityDetector.reset()
        qualityFilter.reset()
        print("🔄 Production enhancements reset")
    }
    
    /// Toggles Voice Activity Detection
    func toggleVAD(_ enabled: Bool) {
        isVADEnabled = enabled
        if !enabled {
            voiceActivityDetector.reset()
        }
        print("🎤 VAD \(enabled ? "enabled" : "disabled")")
    }
    
    /// Toggles Quality Filtering
    func toggleQualityFilter(_ enabled: Bool) {
        isQualityFilterEnabled = enabled
        if !enabled {
            qualityFilter.reset()
        }
        print("🔍 Quality Filter \(enabled ? "enabled" : "disabled")")
    }
    
    /// Gets a comprehensive production report
    func getProductionReport() -> ProductionReport {
        let vadStats = getVADStatistics()
        let qualityStats = getQualityStatistics()
        let transcriptionStats = getTranscriptionStatistics()
        
        return ProductionReport(
            vadStatistics: vadStats,
            qualityStatistics: qualityStats,
            transcriptionStatistics: transcriptionStats,
            vadEnabled: isVADEnabled,
            qualityFilterEnabled: isQualityFilterEnabled,
            currentAudioLevel: audioLevel,
            recognitionState: recognitionState,
            connectionStatus: connectionStatus
        )
    }
    
    // MARK: - Private Methods
    
    private func setupAudioFormat() {
        // Create a standardized format for speech recognition
        // Use 16kHz mono 16-bit PCM which is optimal for speech recognition
        audioFormat = AVAudioFormat(
            commonFormat: .pcmFormatInt16,
            sampleRate: 16000,
            channels: 1,
            interleaved: false
        )
        
        if audioFormat == nil {
            // Fallback to a safe format if the above fails
            audioFormat = AVAudioFormat(
                commonFormat: .pcmFormatFloat32,
                sampleRate: 16000,
                channels: 1,
                interleaved: false
            )
        }
    }
    
    private func setupNotifications() {
        // Audio session interruption handling
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(audioSessionInterruption),
            name: AVAudioSession.interruptionNotification,
            object: nil
        )
        
        // Audio route change handling
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(audioRouteChanged),
            name: AVAudioSession.routeChangeNotification,
            object: nil
        )
        
        // App lifecycle handling
        #if os(iOS)
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(appDidEnterBackground),
            name: UIApplication.didEnterBackgroundNotification,
            object: nil
        )
        
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(appWillEnterForeground),
            name: UIApplication.willEnterForegroundNotification,
            object: nil
        )
        #endif
    }
    
    @objc private func audioSessionInterruption(notification: Notification) {
        guard let userInfo = notification.userInfo,
              let typeValue = userInfo[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: typeValue) else {
            return
        }
        
        switch type {
        case .began:
            if isRecording {
                stopRecognition()
            }
        case .ended:
            if let optionsValue = userInfo[AVAudioSessionInterruptionOptionKey] as? UInt {
                let options = AVAudioSession.InterruptionOptions(rawValue: optionsValue)
                if options.contains(.shouldResume) && recognitionState == .idle {
                    // Optionally restart recognition
                }
            }
        @unknown default:
            break
        }
    }
    
    @objc private func audioRouteChanged(notification: Notification) {
        // Handle audio route changes (e.g., headphones plugged/unplugged)
        if isRecording {
            // May need to restart recognition with new audio route
        }
    }
    
    @objc private func appDidEnterBackground() {
        if isRecording {
            stopRecognition()
        }
    }
    
    @objc private func appWillEnterForeground() {
        // App returning from background
        connectionStatus = .disconnected
    }
    
    private func requestPermissions(completion: @escaping (Bool) -> Void) {
        AVAudioSession.sharedInstance().requestRecordPermission { granted in
            DispatchQueue.main.async {
                completion(granted)
            }
        }
    }
    
    private func startRecognitionWithPermission() {
        recognitionState = .starting
        recognitionError = nil
        sequenceNumber = 0
        audioBuffer.removeAll()
        
        // Create new session
        currentSession = TranscriptionSession(language: selectedLanguage)
        
        // Configure audio session
        configureAudioSession()
        
        // Setup providers
        setupProvidersForLanguage(selectedLanguage)
        
        // If using Apple provider, let it manage audio capture (no tap)
        if currentProvider?.providerType == .apple {
            isRecording = true
            recognitionState = .listening
            connectionStatus = .connected
            
            // Start recognition with provider (Apple manages its own AVAudioEngine)
            startProviderRecognition()
            
            // Optionally start level monitoring (not available from Apple provider here)
            startAudioLevelMonitoring()
            return
        }
        
        // Install audio tap for external providers
        installAudioTap()
        
        // Start audio engine
        startAudioEngine()
        
        // Start audio level monitoring
        startAudioLevelMonitoring()
    }
    
    private func configureAudioSession() {
        do {
            let audioSession = AVAudioSession.sharedInstance()
            
            // Configure for speech recognition with optimal settings
            try audioSession.setCategory(
                .record,  // Use .record for dedicated speech input
                mode: .measurement,  // Use .measurement for accurate audio capture
                options: [.allowBluetooth]
            )
            
            // Set preferred sample rate and IO buffer duration for speech recognition
            try audioSession.setPreferredSampleRate(16000)
            try audioSession.setPreferredIOBufferDuration(0.02) // 20ms buffer
            
            try audioSession.setActive(true)
            
            let actualSampleRate = audioSession.sampleRate
            let actualChannels = audioSession.inputNumberOfChannels
            
            print("🔊 Audio session configured: sampleRate=\(actualSampleRate), channels=\(actualChannels)")
            print("🎯 Requested 16kHz, got \(actualSampleRate)Hz - \(actualSampleRate == 16000 ? "✅ MATCHED" : "⚠️ DIFFERENT")")
            
        } catch {
            print("❌ Audio session configuration failed: \(error.localizedDescription)")
            recognitionError = SpeechProviderError.processingError(error.localizedDescription)
        }
    }
    
    private func setupProvidersForLanguage(_ language: SupportedLanguage) {
        // Determine primary provider (respect per-language override, then global)
        let perLang = config.providerOverride(for: language)
        let primaryType: SpeechProviderType = perLang ?? config.preferredProviderOverride ?? language.preferredProvider
        switch primaryType {
        case .google:
            currentProvider = googleSpeechService
        case .reverie:
            currentProvider = reverieAPI
        case .apple:
            currentProvider = AppleSpeechService()
        }
        
        // Setup fallback provider: prefer language fallback if it differs from primary
        if let fallbackType = language.fallbackProvider, fallbackType != primaryType {
            switch fallbackType {
            case .google:
                fallbackProvider = googleSpeechService
            case .reverie:
                fallbackProvider = reverieAPI
            case .apple:
                fallbackProvider = AppleSpeechService()
            }
        } else {
            // Choose a reasonable alternative not equal to primary
            let all: [SpeechProviderType] = [.google, .reverie, .apple]
            if let alt = all.first(where: { $0 != primaryType }) {
                switch alt {
                case .google: fallbackProvider = googleSpeechService
                case .reverie: fallbackProvider = reverieAPI
                case .apple: fallbackProvider = AppleSpeechService()
                }
            }
        }
    }
    
    private func installAudioTap() {
        let inputNode = audioEngine.inputNode
        inputNode.removeTap(onBus: 0)
        
        // Get the input format from the hardware
        let inputFormat = inputNode.outputFormat(forBus: 0)
        
        // Validate the format before installing tap
        guard inputFormat.sampleRate > 0 && inputFormat.channelCount > 0 else {
            print("❌ Invalid input format: sampleRate=\(inputFormat.sampleRate), channels=\(inputFormat.channelCount)")
            recognitionError = SpeechProviderError.processingError("Invalid audio format")
            return
        }
        
        // Create the desired output format for speech recognition (16kHz mono)
        guard let speechFormat = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: 16000,
            channels: 1,
            interleaved: false
        ) else {
            print("❌ Failed to create speech recognition format")
            return
        }
        
        print("🎤 Input format: \(inputFormat.sampleRate)Hz, \(inputFormat.channelCount) channels")
        print("🎯 Output format: \(speechFormat.sampleRate)Hz, \(speechFormat.channelCount) channels")
        
        // Optional pre-EQ filtering chain: input -> EQ(HP/LP) -> mixer -> tap
        if config.enableAudioPreEQ {
            // Detach previous chain if any
            if let eq = eqNode { audioEngine.detach(eq) }
            if let mixer = tapMixerNode { audioEngine.detach(mixer) }
            
            let eq = AVAudioUnitEQ(numberOfBands: 2)
            // High-pass
            let hp = eq.bands[0]
            hp.filterType = .highPass
            hp.frequency = Float(config.preEQHighPassHz)
            hp.bypass = false
            hp.bandwidth = 0.5
            // Low-pass
            let lp = eq.bands[1]
            lp.filterType = .lowPass
            lp.frequency = Float(config.preEQLowPassHz)
            lp.bypass = false
            lp.bandwidth = 0.5
            
            let mixer = AVAudioMixerNode()
            mixer.outputVolume = 1.0
            
            audioEngine.attach(eq)
            audioEngine.attach(mixer)
            
            audioEngine.connect(inputNode, to: eq, format: inputFormat)
            audioEngine.connect(eq, to: mixer, format: inputFormat)
            
            // Install tap on mixer with format conversion to 16kHz mono
            mixer.installTap(onBus: 0,
                             bufferSize: AVAudioFrameCount(config.audioBufferSize),
                             format: speechFormat) { [weak self] buffer, _ in
                self?.processAudioBuffer(buffer)
            }
            
            self.eqNode = eq
            self.tapMixerNode = mixer
            self.tappedNode = mixer
        } else {
            // Install tap with format conversion to 16kHz mono directly on input
            inputNode.installTap(
                onBus: 0,
                bufferSize: AVAudioFrameCount(config.audioBufferSize),
                format: speechFormat
            ) { [weak self] buffer, _ in
                self?.processAudioBuffer(buffer)
            }
            self.tappedNode = inputNode
        }
    }
    
    private func startAudioEngine() {
        do {
            audioEngine.prepare()
            try audioEngine.start()
            
            isRecording = true
            recognitionState = .listening
            connectionStatus = .connected
            lastChunkTime = Date()
            
            // Start recognition with providers
            startProviderRecognition()
            
        } catch {
            recognitionError = SpeechProviderError.processingError(error.localizedDescription)
            recognitionState = .error
        }
    }
    
    private func startProviderRecognition() {
        let config = RecognitionConfig(
            language: selectedLanguage,
            sampleRateHertz: 16000,
            audioChannelCount: 1
        )
        
        currentProvider?.startContinuousRecognition(
            config: config,
            onPartialResult: { [weak self] partialText in
                self?.partialTranscription = partialText
            },
            onFinalResult: { [weak self] result in
                self?.handleFinalResult(result, from: .primary)
            },
            onError: { [weak self] error in
                self?.handleProviderError(error, from: .primary)
            }
        )
        
        fallbackProvider?.startContinuousRecognition(
            config: config,
            onPartialResult: { [weak self] partialText in
                // Only use fallback partial results if primary is not working
                if self?.currentProvider?.isRecognizing != true {
                    self?.partialTranscription = partialText
                }
            },
            onFinalResult: { [weak self] result in
                self?.handleFinalResult(result, from: .fallback)
            },
            onError: { [weak self] error in
                self?.handleProviderError(error, from: .fallback)
            }
        )
    }
    
    private func processAudioBuffer(_ buffer: AVAudioPCMBuffer) {
        guard isRecording else { return }
        
        // Enhanced diagnostic analysis
        let analysis = AudioDiagnostic.analyzeAudioBuffer(buffer)
        
        // Voice Activity Detection with enhanced logging
        var shouldProcessAudio = true
        
        if isVADEnabled {
            // Feed VAD with smaller ~20ms sub-frames even if system delivers ~100ms
            let desiredFrameSamples = max(80, min(480, EnvironmentConfig.shared.audioBufferSize)) // clamp safety
            var lastVadResult: VoiceActivityResult?
            if let chan = buffer.floatChannelData {
                let base = chan[0]
                let total = Int(buffer.frameLength)
                var idx = 0
                while idx < total {
                    let segLen = min(desiredFrameSamples, total - idx)
                    if let seg = AVAudioPCMBuffer(pcmFormat: buffer.format, frameCapacity: AVAudioFrameCount(segLen)) {
                        seg.frameLength = AVAudioFrameCount(segLen)
                        // Copy samples for mono channel
                        if let dst = seg.floatChannelData?[0] {
                            dst.assign(from: base.advanced(by: idx), count: segLen)
                        }
                        lastVadResult = voiceActivityDetector.analyzeAudioBuffer(seg)
                    }
                    idx += desiredFrameSamples
                }
            } else {
                // Fallback: analyze the whole buffer
                lastVadResult = voiceActivityDetector.analyzeAudioBuffer(buffer)
            }
            shouldProcessAudio = voiceActivityDetector.shouldProcessAudio
            
            if config.enableDebugLogging, let vadResult = lastVadResult {
                // Enhanced VAD logging with diagnostic insights
                let vadIcon = vadResult.energy > 0.001 ? "🗣️ SPEECH" : "🔇 SILENCE"
                let overallState = shouldProcessAudio ? "ACTIVE" : "INACTIVE"
                let diagnosticHint = analysis.containsSpeech ? "📊 DIAGNOSTIC: SPEECH" : "📊 DIAGNOSTIC: NO-SPEECH"
                print("🎙️ [VAD] \(vadIcon) | Energy: \(String(format: "%.4f", vadResult.energy)) | ZC: \(vadResult.zeroCrossingsPerSec) | Level: \(String(format: "%.4f", vadResult.audioLevel)) | NF: \(String(format: "%.4f", vadResult.noiseFloor)) | Overall: \(overallState) | \(diagnosticHint)")
            }
            
            // Show detailed diagnostic when transcriptions are failing
            if config.enableDebugLogging && shouldProcessAudio && !analysis.containsSpeech {
                AudioDiagnostic.logDetailedAnalysis(buffer, context: "VAD-MISMATCH")
            }
            
            // Update audio level from last VAD result if available
            if let vadResult = lastVadResult {
                DispatchQueue.main.async {
                    self.audioLevel = vadResult.audioLevel
                }
            }
            
            // Skip API calls if no speech is detected and VAD suggests skipping
            if !shouldProcessAudio {
                return
            }
        } else {
            // Fallback: Update audio level using original method
            updateAudioLevel(from: buffer)
        }
        
        // Convert buffer to data
        guard let audioData = convertBufferToData(buffer) else { 
            print("❌ Failed to convert audio buffer to data")
            return 
        }
        
        // Enhanced diagnostic logging
        let frameLength = buffer.frameLength
        let format = buffer.format
        let sampleRate = format.sampleRate
        let channels = format.channelCount
        let dataSize = audioData.count
        let hasNonZeroData = audioData.contains { $0 != 0 }
        
        if config.enableDebugLogging {
            print("🔊 Buffer: \(frameLength) frames, \(sampleRate)Hz, \(channels)ch → \(dataSize) bytes [\(hasNonZeroData ? "✅ HAS AUDIO" : "⚠️ SILENT")] | RMS: \(String(format: "%.6f", analysis.rmsEnergy)) | SNR: \(String(format: "%.1f", analysis.signalToNoiseRatio))dB")
        }
        
        // If we consistently get empty transcripts, log detailed diagnostic
        if config.enableDebugLogging && hasNonZeroData && analysis.hasValidAudio && !analysis.containsSpeech {
            // Use a class-level counter for diagnostics
            diagnosticCounter += 1
            
            // Log detailed analysis every 10 buffers when transcriptions are failing
            if diagnosticCounter % 10 == 0 {
                AudioDiagnostic.logDetailedAnalysis(buffer, context: "TRANSCRIPTION-ISSUE")
            }
        }
        
        Task { @MainActor in
            appendAudioData(audioData)
        }
    }
    
    private func updateAudioLevel(from buffer: AVAudioPCMBuffer) {
        var rms: Float = 0.0
        
        if buffer.format.commonFormat == .pcmFormatFloat32 {
            guard let channelData = buffer.floatChannelData else { return }
            let channelDataArray = UnsafeBufferPointer(start: channelData[0], count: Int(buffer.frameLength))
            rms = sqrt(channelDataArray.map { $0 * $0 }.reduce(0, +) / Float(buffer.frameLength))
        } else if buffer.format.commonFormat == .pcmFormatInt16 {
            guard let channelData = buffer.int16ChannelData else { return }
            let channelDataArray = UnsafeBufferPointer(start: channelData[0], count: Int(buffer.frameLength))
            // Convert Int16 to Float32 range for RMS calculation
            let floatSamples = channelDataArray.map { Float($0) / 32767.0 }
            rms = sqrt(floatSamples.map { $0 * $0 }.reduce(0, +) / Float(buffer.frameLength))
        } else {
            // Default fallback
            rms = 0.0
        }
        
        let db = rms > 0 ? 20 * log10(rms) : -60.0
        
        // Normalize to 0-1 range
        let normalizedLevel = max(0, min(1, (db + 60) / 60)) // -60dB to 0dB mapped to 0-1
        
        DispatchQueue.main.async {
            self.audioLevel = normalizedLevel
        }
    }
    
    private func convertBufferToData(_ buffer: AVAudioPCMBuffer) -> Data? {
        // Handle both Float32 and Int16 formats
        let frameLength = Int(buffer.frameLength)
        let channelCount = Int(buffer.format.channelCount)
        
        if buffer.format.commonFormat == .pcmFormatFloat32 {
            // Convert Float32 to Int16
            guard let channelData = buffer.floatChannelData else { return nil }
            
            var data = Data(capacity: frameLength * channelCount * 2) // 2 bytes per Int16
            
            for frame in 0..<frameLength {
                for channel in 0..<channelCount {
                    let sample = channelData[channel][frame]
                    // Convert Float32 (-1.0 to 1.0) to Int16 (-32768 to 32767)
                    let int16Sample = Int16(max(-1.0, min(1.0, sample)) * 32767.0)
                    data.append(contentsOf: withUnsafeBytes(of: int16Sample.littleEndian) { Array($0) })
                }
            }
            
            return data
            
        } else if buffer.format.commonFormat == .pcmFormatInt16 {
            // Handle Int16 format directly
            guard let channelData = buffer.int16ChannelData else { return nil }
            
            var data = Data(capacity: frameLength * channelCount * 2) // 2 bytes per Int16
            
            for frame in 0..<frameLength {
                for channel in 0..<channelCount {
                    let sample = channelData[channel][frame]
                    data.append(contentsOf: withUnsafeBytes(of: sample.littleEndian) { Array($0) })
                }
            }
            
            return data
        }
        
        return nil
    }
    
    private func appendAudioData(_ data: Data) {
        audioBuffer.append(data)
        
        let now = Date()
        let timeSinceLastChunk = now.timeIntervalSince(lastChunkTime)
        
        // Send chunk if buffer is full or enough time has passed
        if audioBuffer.count >= chunkSize || timeSinceLastChunk >= 2.0 {
            let chunkToSend = audioBuffer
            audioBuffer.removeAll()
            lastChunkTime = now
            
            sendAudioChunk(chunkToSend, isFinal: false)
        }
    }
    
    private func sendAudioChunk(_ data: Data, isFinal: Bool) {
        sequenceNumber += 1
        
        let recognitionConfig = RecognitionConfig(
            language: selectedLanguage,
            sampleRateHertz: 16000,
            audioChannelCount: 1
        )
        
        currentProvider?.processAudio(
            data: data,
            config: recognitionConfig,
            isLast: isFinal
        ) { [weak self] result in
            DispatchQueue.main.async {
                self?.handleAudioProcessResult(result, from: .primary)
            }
        }
        
        fallbackProvider?.processAudio(
            data: data,
            config: recognitionConfig,
            isLast: isFinal
        ) { [weak self] result in
            DispatchQueue.main.async {
                self?.handleAudioProcessResult(result, from: .fallback)
            }
        }
    }
    
    private func sendFinalAudioChunk() {
        audioQueue.async { [weak self] in
            guard let self = self, !self.audioBuffer.isEmpty else { return }
            self.sendAudioChunk(self.audioBuffer, isFinal: true)
            self.audioBuffer.removeAll()
        }
    }
    
    private func handleRecognitionResult(_ result: Result<String, Error>, from source: ProviderSource) {
        switch result {
        case .success(let transcript):
            // Clear any previous errors when we get successful results
            if recognitionError != nil {
                recognitionError = nil
                connectionStatus = .connected
            }
            
            // Apply quality filtering if enabled
            if isQualityFilterEnabled && !transcript.isEmpty {
                let providerName = source == .primary 
                    ? (currentProvider?.providerType.rawValue ?? "unknown")
                    : (fallbackProvider?.providerType.rawValue ?? "fallback")
                
                // Get confidence from actual provider (this needs to be passed from providers)
                let confidence: Float = 0.8 // Placeholder - should come from actual provider response
                
                let filteredResult = qualityFilter.filterTranscription(
                    text: transcript,
                    confidence: confidence,
                    provider: providerName
                )
                
                // Only proceed if the transcription passes quality filtering
                if filteredResult.accepted {
                    // Romanize output if enabled and applicable
                    let outputText: String = {
                        if config.enableRomanizationOutput && selectedLanguage.supportsRomanization {
                            return Romanizer.romanize(
                                filteredResult.filteredText,
                                language: selectedLanguage,
                                style: config.romanizationStyle,
                                lowercase: config.romanizeLowercaseOutput
                            )
                        } else {
                            return filteredResult.filteredText
                        }
                    }()
                    
                    let transcriptionResult = TranscriptionResult(
                        text: outputText,
                        confidence: filteredResult.confidence,
                        isFinal: source == .primary,
                        languageDetected: selectedLanguage,
                        provider: source == .primary ? (currentProvider?.providerType ?? .google) : (fallbackProvider?.providerType ?? .reverie)
                    )
                    
                    currentSession?.addResult(transcriptionResult)
                    
                    if transcriptionResult.isFinal {
                        currentTranscription = buildFullTranscription()
                    } else {
                        partialTranscription = outputText
                    }
                    
                    print("✅ [\(source == .primary ? "Primary" : "Fallback")] Transcription: '\(outputText)'")
                }
                
                // Check for quality suggestions
                if let suggestion = qualityFilter.getSuggestionForUser() {
                    print("💬 Quality Suggestion: \(suggestion)")
                    // You might want to show this to the user via a notification or UI element
                }
            } else if !transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                // Romanize output if enabled and applicable
                let outputText: String = {
                    if config.enableRomanizationOutput && selectedLanguage.supportsRomanization {
                        return Romanizer.romanize(
                            transcript,
                            language: selectedLanguage,
                            style: config.romanizationStyle,
                            lowercase: config.romanizeLowercaseOutput
                        )
                    } else {
                        return transcript
                    }
                }()
                
                // No quality filtering - use original logic
                let transcriptionResult = TranscriptionResult(
                    text: outputText,
                    confidence: 0.8,
                    isFinal: source == .primary,
                    languageDetected: selectedLanguage,
                    provider: source == .primary ? (currentProvider?.providerType ?? .google) : (fallbackProvider?.providerType ?? .reverie)
                )
                
                currentSession?.addResult(transcriptionResult)
                
                if transcriptionResult.isFinal {
                    currentTranscription = buildFullTranscription()
                } else {
                    partialTranscription = outputText
                }
                
                print("✅ [\(source == .primary ? "Primary" : "Fallback")] Transcription: '\(outputText)'")
            }
            
        case .failure(let error):
            print("❌ [\(source == .primary ? "Primary" : "Fallback")] Provider error: \(error.localizedDescription)")
            
            // Only show errors in UI if this is a primary provider failure AND we don't have a working fallback
            // OR if both providers have failed
            if source == .primary && fallbackProvider != nil {
                // Primary failed but we have fallback - don't show error yet, wait for fallback result
                print("⚠️ Primary provider failed, waiting for fallback provider...")
            } else if source == .fallback || fallbackProvider == nil {
                recognitionError = error
                connectionStatus = .error
            }
        }
    }
    
    private func handleFinalResult(_ result: TranscriptionResult, from source: ProviderSource) {
        // Clear any previous errors when we get successful results
        if recognitionError != nil {
            recognitionError = nil
            connectionStatus = .connected
        }
        
        // Apply quality filtering if enabled
        if isQualityFilterEnabled && !result.text.isEmpty {
            let filteredResult = qualityFilter.filterTranscription(
                text: result.text,
                confidence: result.confidence,
                provider: result.provider.rawValue
            )
            
            // Only proceed if the transcription passes quality filtering
            if filteredResult.accepted {
                // Romanize output if enabled and applicable
                let outputText: String = {
                    if config.enableRomanizationOutput && selectedLanguage.supportsRomanization {
                        return Romanizer.romanize(
                            filteredResult.filteredText,
                            language: selectedLanguage,
                            style: config.romanizationStyle,
                            lowercase: config.romanizeLowercaseOutput
                        )
                    } else {
                        return filteredResult.filteredText
                    }
                }()
                
                let transcriptionResult = TranscriptionResult(
                    text: outputText,
                    confidence: filteredResult.confidence,
                    isFinal: true,
                    provider: result.provider
                )
                
                currentSession?.addResult(transcriptionResult)
                currentTranscription = buildFullTranscription()
                
                print("✅ [\(source == .primary ? "Primary" : "Fallback")] Final result: '\(outputText)'")
            }
        } else if !result.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            // Romanize output if enabled and applicable
            let outputText: String = {
                if config.enableRomanizationOutput && selectedLanguage.supportsRomanization {
                    return Romanizer.romanize(
                        result.text,
                        language: selectedLanguage,
                        style: config.romanizationStyle,
                        lowercase: config.romanizeLowercaseOutput
                    )
                } else {
                    return result.text
                }
            }()
            
            let transcriptionResult = TranscriptionResult(
                text: outputText,
                confidence: result.confidence,
                isFinal: true,
                provider: result.provider
            )
            
            currentSession?.addResult(transcriptionResult)
            currentTranscription = buildFullTranscription()
            
            print("✅ [\(source == .primary ? "Primary" : "Fallback")] Final result: '\(outputText)'")
        }
    }
    
    private func handleProviderError(_ error: SpeechProviderError, from source: ProviderSource) {
        print("❌ [\(source == .primary ? "Primary" : "Fallback")] Provider error: \(error.localizedDescription)")
        
        // Only show errors in UI if this is a primary provider failure AND we don't have a working fallback
        // OR if both providers have failed
        if source == .primary && fallbackProvider != nil {
            // Primary failed but we have fallback - don't show error yet
            print("⚠️ Primary provider failed, waiting for fallback provider...")
        } else if source == .fallback || fallbackProvider == nil {
            recognitionError = error
            connectionStatus = .error
        }
    }
    
    private func handleAudioProcessResult(_ result: Result<TranscriptionResult, SpeechProviderError>, from source: ProviderSource) {
        switch result {
        case .success(let transcriptionResult):
            if transcriptionResult.isFinal {
                handleFinalResult(transcriptionResult, from: source)
            } else if !transcriptionResult.text.isEmpty {
                partialTranscription = transcriptionResult.text
            }
            
        case .failure(let error):
            handleProviderError(error, from: source)
        }
    }
    
    private func buildFullTranscription() -> String {
        return currentSession?.fullTranscription ?? ""
    }
    
    private func startAudioLevelMonitoring() {
        audioLevelTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            // Audio level is updated in processAudioBuffer
            // This timer ensures the UI stays responsive
        }
    }
    
    private func stopAudioLevelMonitoring() {
        audioLevelTimer?.invalidate()
        audioLevelTimer = nil
        audioLevel = 0.0
    }
    
    private func loadUserPreferences() {
        if let languageRaw = UserDefaults.standard.object(forKey: "SelectedLanguage") as? String,
           let language = SupportedLanguage(rawValue: languageRaw) {
            selectedLanguage = language
        }
    }
    
    private func saveUserPreferences() {
        UserDefaults.standard.set(selectedLanguage.rawValue, forKey: "SelectedLanguage")
    }
    
    private func cleanup() {
        audioLevelTimer?.invalidate()
        cancellables.removeAll()
        
        if audioEngine.isRunning {
            audioEngine.inputNode.removeTap(onBus: 0)
            audioEngine.stop()
        }
        
        // Clean up production enhancement components
        voiceActivityDetector.reset()
        qualityFilter.reset()
        
        NotificationCenter.default.removeObserver(self)
        
        print("🧽 SpeechCoordinator cleaned up")
    }
}

// MARK: - Supporting Types

enum ProviderSource {
    case primary
    case fallback
}

enum RecognitionState {
    case idle
    case starting
    case listening
    case processing
    case stopping
    case error
    
    var description: String {
        switch self {
        case .idle: return "Ready"
        case .starting: return "Starting..."
        case .listening: return "Listening"
        case .processing: return "Processing..."
        case .stopping: return "Stopping..."
        case .error: return "Error"
        }
    }
}

enum ConnectionStatus {
    case disconnected
    case connecting
    case connected
    case error
    
    var description: String {
        switch self {
        case .disconnected: return "Disconnected"
        case .connecting: return "Connecting..."
        case .connected: return "Connected"
        case .error: return "Connection Error"
        }
    }
}

// MARK: - Production Enhancement Types

struct ProductionReport {
    let vadStatistics: VADStatistics
    let qualityStatistics: QualityFilterStatistics
    let transcriptionStatistics: TranscriptionStatistics
    let vadEnabled: Bool
    let qualityFilterEnabled: Bool
    let currentAudioLevel: Float
    let recognitionState: RecognitionState
    let connectionStatus: ConnectionStatus
    
    var summary: String {
        var summary = "📊 Production Report:\n"
        summary += "• VAD: \(vadEnabled ? "✅ On" : "❌ Off") | Speech: \(String(format: "%.1f%%", vadStatistics.speechRatio * 100))\n"
        summary += "• Quality: \(qualityFilterEnabled ? "✅ On" : "❌ Off") | Acceptance: \(String(format: "%.1f%%", qualityStatistics.acceptanceRate * 100))\n"
        summary += "• Audio Level: \(String(format: "%.2f", currentAudioLevel)) | State: \(recognitionState.description)\n"
        summary += "• Connection: \(connectionStatus.description)"
        return summary
    }
}

