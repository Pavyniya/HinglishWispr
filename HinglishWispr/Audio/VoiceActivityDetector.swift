//
//  VoiceActivityDetector.swift
//  HinglishWispr
//
//  Created on 19/09/2025.
//

import Foundation
import Accelerate
import AVFoundation

/// Voice Activity Detection (VAD) system to intelligently detect speech vs silence
class VoiceActivityDetector {
    
    // MARK: - Configuration
    private struct Config {
        static let energyThreshold: Float = 0.002        // Base threshold (RMS)
        static let silenceTimeout: TimeInterval = 2.0    // Hangover after speech ends
        
        // ZCR thresholds are now in crossings-per-second
        static let zcrMinPerSec: Float = 80
        static let zcrMaxPerSec: Float = 1200
        
        // Speech band (approx.)
        static let minSpectralCentroid: Float = 300
        static let maxSpectralCentroid: Float = 3500
        
        // Hysteresis (with 100ms frames @16kHz)
        static let startFramesRequired: Int = 2   // ~200ms to start
        static let stopFramesRequired: Int = 3    // ~300ms to stop
        
        // Noise floor adaptation
        static let noiseEmaAlpha: Float = 0.05
        static let noiseFloorMin: Float = 0.00015
        static let noiseFloorMax: Float = 0.02
        static let energyMarginOverNoise: Float = 1.8
    }
    
    // MARK: - State Management
    private var energyHistory: [Float] = []
    private var zcrHistoryPerSec: [Float] = []
    
    private var speechFrameCount = 0
    private var totalFrameCount = 0
    private var lastSpeechTime: Date?
    private var currentSpeechDuration: TimeInterval = 0
    
    private var consecutiveSpeechFrames = 0
    private var consecutiveSilenceFrames = 0
    private var speechActive = false
    
    private var noiseFloorRMS: Float = Config.noiseFloorMin
    
    private let historySize = 10  // Number of frames to keep in history
    
    // MARK: - Audio Level Monitoring
    private var currentAudioLevel: Float = 0.0
    private var peakAudioLevel: Float = 0.0
    private var averageAudioLevel: Float = 0.0
    private var levelHistory: [Float] = []
    
    var audioLevel: Float { currentAudioLevel }
    var peakLevel: Float { peakAudioLevel }
    var averageLevel: Float { averageAudioLevel }
    
    // MARK: - Speech Detection
    var isSpeechDetected: Bool {
        return speechActive
    }
    
    var shouldProcessAudio: Bool {
        return isSpeechDetected || (lastSpeechTime?.timeIntervalSinceNow ?? -Double.infinity) > -Config.silenceTimeout
    }
    
    // MARK: - Audio Analysis
    func analyzeAudioBuffer(_ buffer: AVAudioPCMBuffer) -> VoiceActivityResult {
        guard let floatChannelData = buffer.floatChannelData,
              let raw = floatChannelData[0] as UnsafeMutablePointer<Float>? else {
            return VoiceActivityResult(hasSpeech: false, energy: 0.0, zeroCrossingsPerSec: 0, audioLevel: 0.0, noiseFloor: noiseFloorRMS)
        }
        
        let frameCount = Int(buffer.frameLength)
        let sampleRate = buffer.format.sampleRate
        let frameDuration = Float(frameCount) / Float(sampleRate)
        
        // Copy, DC-remove, and light low-pass smooth to reduce spurious zero-crossings from HF noise
        let filtered = preprocessSamples(raw, count: frameCount)
        
        // Calculate RMS energy on original (unfiltered) signal
        let energy = calculateRMSEnergy(samples: raw, count: frameCount)
        
        // Calculate ZCR per second on filtered samples
        let zcrPerSec = calculateZeroCrossingPerSecond(samples: filtered, count: filtered.count, sampleRate: Float(sampleRate))
        
        // Update audio level monitoring
        updateAudioLevels(energy: energy)
        
        // Update history
        updateHistory(energy: energy, zcrPerSec: zcrPerSec)
        
        // Determine if this frame contains speech
        let hasSpeech = detectSpeechInFrame(energy: energy, zcrPerSec: zcrPerSec, samples: filtered, sampleRate: Float(sampleRate))
        
        // Update speech tracking
        updateSpeechTracking(hasSpeech: hasSpeech, duration: Double(frameDuration))
        
        let result = VoiceActivityResult(
            hasSpeech: hasSpeech,
            energy: energy,
            zeroCrossingsPerSec: Int(zcrPerSec.rounded()),
            audioLevel: currentAudioLevel,
            noiseFloor: noiseFloorRMS
        )
        
        logDetectionResult(result: result)
        return result
    }
    
    // MARK: - Private Methods
    
    private func calculateRMSEnergy(samples: UnsafeMutablePointer<Float>, count: Int) -> Float {
        var sum: Float = 0.0
        vDSP_svesq(samples, 1, &sum, vDSP_Length(count))
        return sqrt(sum / Float(count))
    }
    
    private func preprocessSamples(_ samples: UnsafeMutablePointer<Float>, count: Int) -> [Float] {
        // Remove DC by subtracting mean and apply a short moving-average low-pass (5 taps)
        var mean: Float = 0
        vDSP_meanv(samples, 1, &mean, vDSP_Length(count))
        var ac: [Float] = Array(repeating: 0, count: count)
        var negMean = -mean
        vDSP_vsadd(samples, 1, &negMean, &ac, 1, vDSP_Length(count))
        
        if count < 5 { return ac }
        
        var smoothed = ac
        let w = 2 // +/-2 around center
        for i in 0..<count {
            let start = max(0, i - w)
            let end = min(count - 1, i + w)
            var acc: Float = 0
            let n = end - start + 1
            for j in start...end { acc += ac[j] }
            smoothed[i] = acc / Float(n)
        }
        return smoothed
    }
    
    private func calculateZeroCrossingPerSecond(samples: [Float], count: Int, sampleRate: Float) -> Float {
        guard count > 1 else { return 0 }
        var crossings = 0
        var prev = samples[0]
        for i in 1..<count {
            let x = samples[i]
            if (prev >= 0 && x < 0) || (prev < 0 && x >= 0) { crossings += 1 }
            prev = x
        }
        // Convert count-in-frame to per-second
        let durationSec = Float(count) / sampleRate
        if durationSec <= 0 { return 0 }
        let perSec = Float(crossings) / durationSec
        // Clamp to a sane range to avoid wild spikes
        return min(perSec, 4000)
    }
    
    private func updateAudioLevels(energy: Float) {
        currentAudioLevel = energy
        
        // Update peak level
        if energy > peakAudioLevel {
            peakAudioLevel = energy
        }
        
        // Update level history for average calculation
        levelHistory.append(energy)
        if levelHistory.count > historySize {
            levelHistory.removeFirst()
        }
        
        // Calculate running average
        averageAudioLevel = levelHistory.reduce(0, +) / Float(levelHistory.count)
    }
    
    private func updateHistory(energy: Float, zcrPerSec: Float) {
        energyHistory.append(energy)
        zcrHistoryPerSec.append(zcrPerSec)
        
        if energyHistory.count > historySize {
            energyHistory.removeFirst()
            zcrHistoryPerSec.removeFirst()
        }
    }
    
    private func detectSpeechInFrame(energy: Float, zcrPerSec: Float, samples: [Float], sampleRate: Float) -> Bool {
        // Update adaptive noise floor using EMA on non-speech-leaning frames
        if !speechActive {
            let alpha = Config.noiseEmaAlpha
            let nf = (1 - alpha) * noiseFloorRMS + alpha * energy
            noiseFloorRMS = min(max(nf, Config.noiseFloorMin), Config.noiseFloorMax)
        }
        
        let snrDb: Float = 20 * log10(max(energy, 1e-9) / max(noiseFloorRMS, 1e-9))
        let dynamicEnergyGate = energy > max(Config.energyThreshold, noiseFloorRMS * Config.energyMarginOverNoise)
        
        // Spectral centroid on current filtered frame (lightweight)
        let centroid = spectralCentroid(samples: samples, sampleRate: sampleRate)
        
        // Gates
        let zcrGate = (zcrPerSec >= Config.zcrMinPerSec && zcrPerSec <= Config.zcrMaxPerSec)
        let spectralGate = (centroid >= Config.minSpectralCentroid && centroid <= Config.maxSpectralCentroid)
        let highFreqNoise = (centroid > 3800 && zcrPerSec > 500)
        
        // Primary decision (hybrid): require energy gate and either reasonable ZCR or spectral+SNR support
        let frameSpeech = dynamicEnergyGate && !highFreqNoise && (zcrGate || (spectralGate && snrDb > 6))
        
        // Hysteresis
        if frameSpeech {
            consecutiveSpeechFrames += 1
            consecutiveSilenceFrames = 0
        } else {
            consecutiveSilenceFrames += 1
            consecutiveSpeechFrames = 0
        }
        
        if !speechActive && consecutiveSpeechFrames >= Config.startFramesRequired {
            speechActive = true
        }
        if speechActive && consecutiveSilenceFrames >= Config.stopFramesRequired {
            speechActive = false
        }
        
        return frameSpeech
    }
    
    private func spectralCentroid(samples: [Float], sampleRate: Float) -> Float {
        // Coarse spectral centroid using windowed energy bins (fast, no FFT setup)
        let n = samples.count
        if n < 64 { return 0 }
        let windowSize = 64
        var mags: [Float] = []
        mags.reserveCapacity(n / (windowSize / 2))
        for i in stride(from: 0, to: n - windowSize, by: windowSize / 2) {
            var e: Float = 0
            for j in 0..<windowSize { let v = samples[i + j]; e += v * v }
            mags.append(sqrt(max(e, 0)))
        }
        guard !mags.isEmpty else { return 0 }
        let total = mags.reduce(0, +)
        if total <= 0 { return 0 }
        let freqStep = sampleRate / Float(mags.count * 2)
        var num: Float = 0
        for (i, m) in mags.enumerated() { num += Float(i) * freqStep * m }
        return num / total
    }
    
    private func updateSpeechTracking(hasSpeech: Bool, duration: TimeInterval) {
        totalFrameCount += 1
        
        if speechActive {
            speechFrameCount += hasSpeech ? 1 : 0
            lastSpeechTime = Date()
            currentSpeechDuration += duration
        } else {
            // Reset speech duration if we have prolonged silence
            if let lastSpeech = lastSpeechTime,
               lastSpeech.timeIntervalSinceNow < -Config.silenceTimeout {
                currentSpeechDuration = 0
                speechFrameCount = max(0, speechFrameCount - 1) // Gradually reduce speech frame count
            }
        }
        
        // Reset counters periodically to prevent overflow and adapt to new conditions
        if totalFrameCount > 1000 {
            speechFrameCount = Int(Float(speechFrameCount) * 0.8)
            totalFrameCount = Int(Float(totalFrameCount) * 0.8)
        }
    }
    
    private func logDetectionResult(result: VoiceActivityResult) {
        guard EnvironmentConfig.shared.enableDebugLogging else { return }
        let speechStatus = result.hasSpeech ? "🗣️ SPEECH" : "🔇 SILENCE"
        let overallStatus = isSpeechDetected ? "ACTIVE" : "INACTIVE"
        
        print("🎙️ [VAD] \(speechStatus) | Energy: \(String(format: "%.4f", result.energy)) | ZC: \(result.zeroCrossingsPerSec) | Level: \(String(format: "%.4f", result.audioLevel)) | NF: \(String(format: "%.4f", result.noiseFloor)) | Overall: \(overallStatus)")
    }
    
    // MARK: - Reset Methods
    func reset() {
        energyHistory.removeAll()
        zcrHistoryPerSec.removeAll()
        levelHistory.removeAll()
        speechFrameCount = 0
        totalFrameCount = 0
        lastSpeechTime = nil
        currentSpeechDuration = 0
        currentAudioLevel = 0.0
        peakAudioLevel = 0.0
        averageAudioLevel = 0.0
        consecutiveSpeechFrames = 0
        consecutiveSilenceFrames = 0
        speechActive = false
        noiseFloorRMS = Config.noiseFloorMin
        
        print("🔄 [VAD] Voice activity detector reset")
    }
    
    func getStatistics() -> VADStatistics {
        return VADStatistics(
            totalFrames: totalFrameCount,
            speechFrames: speechFrameCount,
            speechRatio: totalFrameCount > 0 ? Float(speechFrameCount) / Float(totalFrameCount) : 0.0,
            currentAudioLevel: currentAudioLevel,
            peakAudioLevel: peakAudioLevel,
            averageAudioLevel: averageAudioLevel,
            speechDuration: currentSpeechDuration,
            isSpeechActive: isSpeechDetected
        )
    }
}

// MARK: - Supporting Structures

struct VoiceActivityResult {
    let hasSpeech: Bool
    let energy: Float
    let zeroCrossingsPerSec: Int
    let audioLevel: Float
    let noiseFloor: Float
}

struct VADStatistics {
    let totalFrames: Int
    let speechFrames: Int
    let speechRatio: Float
    let currentAudioLevel: Float
    let peakAudioLevel: Float
    let averageAudioLevel: Float
    let speechDuration: TimeInterval
    let isSpeechActive: Bool
}
