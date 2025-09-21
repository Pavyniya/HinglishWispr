//
//  AudioDiagnostic.swift
//  HinglishWispr
//
//  Created by Assistant on 19/09/2025.
//  Enhanced audio diagnostic tool for troubleshooting transcription issues
//

import Foundation
import AVFoundation
import Accelerate

class AudioDiagnostic {
    
    // MARK: - Audio Analysis Results
    struct AudioAnalysis {
        let sampleCount: Int
        let duration: TimeInterval
        let sampleRate: Double
        let channels: Int
        
        // Signal characteristics
        let rmsEnergy: Float
        let peakAmplitude: Float
        let zeroCrossingRate: Float
        let spectralCentroid: Float
        let signalToNoiseRatio: Float
        
        // Quality indicators
        let hasValidAudio: Bool
        let containsSpeech: Bool
        let isClipped: Bool
        let isSilent: Bool
        
        // Frequency analysis
        let dominantFrequency: Float
        let spectralRolloff: Float
        let spectralFlux: Float
        
        var description: String {
            return """
            📊 Audio Analysis Report:
            ├─ Basic Info: \(sampleCount) samples, \(String(format: "%.3f", duration))s, \(sampleRate)Hz, \(channels)ch
            ├─ Energy: RMS=\(String(format: "%.6f", rmsEnergy)), Peak=\(String(format: "%.6f", peakAmplitude))
            ├─ Speech Indicators: ZCR=\(String(format: "%.1f", zeroCrossingRate)), SNR=\(String(format: "%.1f", signalToNoiseRatio))dB
            ├─ Frequency: Centroid=\(String(format: "%.0f", spectralCentroid))Hz, Dominant=\(String(format: "%.0f", dominantFrequency))Hz
            ├─ Quality: Valid=\(hasValidAudio), Speech=\(containsSpeech), Clipped=\(isClipped), Silent=\(isSilent)
            └─ Spectral: Rolloff=\(String(format: "%.0f", spectralRolloff))Hz, Flux=\(String(format: "%.3f", spectralFlux))
            """
        }
    }
    
    // MARK: - Public Methods
    
    /// Analyze audio buffer for diagnostic information
    static func analyzeAudioBuffer(_ buffer: AVAudioPCMBuffer) -> AudioAnalysis {
        guard let channelData = buffer.floatChannelData else {
            return createEmptyAnalysis(buffer: buffer)
        }
        
        let sampleCount = Int(buffer.frameLength)
        let sampleRate = buffer.format.sampleRate
        let channels = Int(buffer.format.channelCount)
        let duration = Double(sampleCount) / sampleRate
        
        // Get samples from first channel
        let samples = Array(UnsafeBufferPointer(start: channelData[0], count: sampleCount))
        
        // Perform analysis
        let rmsEnergy = calculateRMSEnergy(samples)
        let peakAmplitude = calculatePeakAmplitude(samples)
        let zeroCrossingRate = calculateZeroCrossingRate(samples, sampleRate: Float(sampleRate))
        let spectralCentroid = calculateSpectralCentroid(samples, sampleRate: Float(sampleRate))
        let snr = calculateSNR(samples)
        let dominantFreq = findDominantFrequency(samples, sampleRate: Float(sampleRate))
        let spectralRolloff = calculateSpectralRolloff(samples, sampleRate: Float(sampleRate))
        let spectralFlux = calculateSpectralFlux(samples)
        
        // Quality assessment
        let hasValidAudio = rmsEnergy > 1e-6 && !samples.allSatisfy { $0 == 0 }
        let isSilent = rmsEnergy < 1e-5
        let isClipped = peakAmplitude > 0.95
        let containsSpeech = assessSpeechPresence(
            rms: rmsEnergy,
            zcr: zeroCrossingRate,
            centroid: spectralCentroid,
            snr: snr
        )
        
        return AudioAnalysis(
            sampleCount: sampleCount,
            duration: duration,
            sampleRate: sampleRate,
            channels: channels,
            rmsEnergy: rmsEnergy,
            peakAmplitude: peakAmplitude,
            zeroCrossingRate: zeroCrossingRate,
            spectralCentroid: spectralCentroid,
            signalToNoiseRatio: snr,
            hasValidAudio: hasValidAudio,
            containsSpeech: containsSpeech,
            isClipped: isClipped,
            isSilent: isSilent,
            dominantFrequency: dominantFreq,
            spectralRolloff: spectralRolloff,
            spectralFlux: spectralFlux
        )
    }
    
    /// Analyze WAV file data for API compatibility
    static func analyzeWAVData(_ wavData: Data) -> (isValid: Bool, details: String) {
        guard wavData.count >= 44 else {
            return (false, "❌ WAV too short: \(wavData.count) bytes (minimum 44)")
        }
        
        // Parse WAV header
        let header = wavData.prefix(44)
        let riffMagic = String(data: header.subdata(in: 0..<4), encoding: .ascii) ?? ""
        let waveMagic = String(data: header.subdata(in: 8..<12), encoding: .ascii) ?? ""
        let fmtMagic = String(data: header.subdata(in: 12..<16), encoding: .ascii) ?? ""
        
        guard riffMagic == "RIFF", waveMagic == "WAVE", fmtMagic == "fmt " else {
            return (false, "❌ Invalid WAV header: RIFF='\(riffMagic)' WAVE='\(waveMagic)' FMT='\(fmtMagic)'")
        }
        
        // Extract format info
        let audioFormat = header.subdata(in: 20..<22).withUnsafeBytes { $0.load(as: UInt16.self) }
        let numChannels = header.subdata(in: 22..<24).withUnsafeBytes { $0.load(as: UInt16.self) }
        let sampleRate = header.subdata(in: 24..<28).withUnsafeBytes { $0.load(as: UInt32.self) }
        let bitsPerSample = header.subdata(in: 34..<36).withUnsafeBytes { $0.load(as: UInt16.self) }
        
        let audioDataSize = wavData.count - 44
        let samples = audioDataSize / (Int(numChannels) * Int(bitsPerSample) / 8)
        let duration = Double(samples) / Double(sampleRate)
        
        let details = """
        ✅ WAV Analysis:
        ├─ Size: \(wavData.count) bytes (\(audioDataSize) audio data)
        ├─ Format: PCM(\(audioFormat)), \(numChannels)ch, \(sampleRate)Hz, \(bitsPerSample)bit
        ├─ Duration: \(String(format: "%.3f", duration))s (\(samples) samples)
        └─ API Compatibility: \(sampleRate == 16000 && numChannels == 1 && bitsPerSample == 16 ? "✅ GOOD" : "⚠️ CHECK")
        """
        
        let isApiCompatible = sampleRate == 16000 && numChannels == 1 && bitsPerSample == 16
        return (isApiCompatible, details)
    }
    
    // MARK: - Private Analysis Methods
    
    private static func createEmptyAnalysis(buffer: AVAudioPCMBuffer) -> AudioAnalysis {
        return AudioAnalysis(
            sampleCount: 0,
            duration: 0,
            sampleRate: buffer.format.sampleRate,
            channels: Int(buffer.format.channelCount),
            rmsEnergy: 0,
            peakAmplitude: 0,
            zeroCrossingRate: 0,
            spectralCentroid: 0,
            signalToNoiseRatio: -100,
            hasValidAudio: false,
            containsSpeech: false,
            isClipped: false,
            isSilent: true,
            dominantFrequency: 0,
            spectralRolloff: 0,
            spectralFlux: 0
        )
    }
    
    private static func calculateRMSEnergy(_ samples: [Float]) -> Float {
        guard !samples.isEmpty else { return 0 }
        
        let sumSquares = samples.reduce(0) { $0 + $1 * $1 }
        return sqrt(sumSquares / Float(samples.count))
    }
    
    private static func calculatePeakAmplitude(_ samples: [Float]) -> Float {
        return samples.map(abs).max() ?? 0
    }
    
    private static func calculateZeroCrossingRate(_ samples: [Float], sampleRate: Float) -> Float {
        guard samples.count > 1 else { return 0 }
        
        var crossings = 0
        for i in 1..<samples.count {
            if (samples[i] >= 0) != (samples[i-1] >= 0) {
                crossings += 1
            }
        }
        
        return Float(crossings) / (Float(samples.count) / sampleRate)
    }
    
    private static func calculateSpectralCentroid(_ samples: [Float], sampleRate: Float) -> Float {
        guard !samples.isEmpty else { return 0 }
        
        // Simple FFT-based spectral centroid estimation
        let fftSize = min(1024, samples.count)
        let fftSamples = Array(samples.prefix(fftSize))
        
        // Perform basic magnitude spectrum calculation
        var magnitudes = [Float]()
        let windowSize = 64
        
        for i in stride(from: 0, to: fftSamples.count - windowSize, by: windowSize/2) {
            let window = Array(fftSamples[i..<min(i + windowSize, fftSamples.count)])
            let energy = window.reduce(0) { $0 + $1 * $1 }
            magnitudes.append(sqrt(energy))
        }
        
        guard !magnitudes.isEmpty else { return 0 }
        
        let totalEnergy = magnitudes.reduce(0, +)
        guard totalEnergy > 0 else { return 0 }
        
        var weightedSum: Float = 0
        let freqStep = sampleRate / Float(magnitudes.count * 2)
        
        for (i, magnitude) in magnitudes.enumerated() {
            let frequency = Float(i) * freqStep
            weightedSum += frequency * magnitude
        }
        
        return weightedSum / totalEnergy
    }
    
    private static func calculateSNR(_ samples: [Float]) -> Float {
        guard !samples.isEmpty else { return -100 }
        
        let rms = calculateRMSEnergy(samples)
        guard rms > 0 else { return -100 }
        
        // Estimate noise floor as minimum RMS in sliding windows
        let windowSize = min(160, samples.count / 10) // ~10ms windows at 16kHz
        var minWindowRMS: Float = Float.greatestFiniteMagnitude
        
        for i in stride(from: 0, to: samples.count - windowSize, by: windowSize) {
            let window = Array(samples[i..<min(i + windowSize, samples.count)])
            let windowRMS = calculateRMSEnergy(window)
            minWindowRMS = min(minWindowRMS, windowRMS)
        }
        
        guard minWindowRMS > 0 else { return 20 }
        return 20 * log10(rms / minWindowRMS)
    }
    
    private static func findDominantFrequency(_ samples: [Float], sampleRate: Float) -> Float {
        guard samples.count >= 64 else { return 0 }
        
        // Simple autocorrelation-based pitch detection
        let maxLag = min(400, samples.count / 4) // Up to ~400Hz at 16kHz
        var bestLag = 0
        var bestCorrelation: Float = 0
        
        for lag in 20...maxLag { // 20 samples = ~800Hz at 16kHz
            var correlation: Float = 0
            let validSamples = samples.count - lag
            
            for i in 0..<validSamples {
                correlation += samples[i] * samples[i + lag]
            }
            
            correlation /= Float(validSamples)
            
            if correlation > bestCorrelation {
                bestCorrelation = correlation
                bestLag = lag
            }
        }
        
        return bestLag > 0 ? sampleRate / Float(bestLag) : 0
    }
    
    private static func calculateSpectralRolloff(_ samples: [Float], sampleRate: Float) -> Float {
        // Simplified spectral rolloff (frequency below which 85% of energy lies)
        let spectralCentroid = calculateSpectralCentroid(samples, sampleRate: sampleRate)
        return spectralCentroid * 2.5 // Rough approximation
    }
    
    private static func calculateSpectralFlux(_ samples: [Float]) -> Float {
        guard samples.count >= 32 else { return 0 }
        
        let windowSize = 32
        var flux: Float = 0
        var prevSpectrum: [Float] = []
        
        for i in stride(from: 0, to: samples.count - windowSize, by: windowSize/2) {
            let window = Array(samples[i..<min(i + windowSize, samples.count)])
            let spectrum = window.map { abs($0) }
            
            if !prevSpectrum.isEmpty {
                let diff = zip(spectrum, prevSpectrum).map { max(0, $0 - $1) }
                flux += diff.reduce(0, +)
            }
            
            prevSpectrum = spectrum
        }
        
        return flux
    }
    
    private static func assessSpeechPresence(rms: Float, zcr: Float, centroid: Float, snr: Float) -> Bool {
        // Enhanced speech detection criteria
        let hasEnoughEnergy = rms > 1e-4
        let hasReasonableZCR = zcr > 10 && zcr < 300 // Typical speech ZCR range
        let hasVoiceLikeSpectrum = centroid > 200 && centroid < 4000 // Voice frequency range
        let hasGoodSNR = snr > 5 // At least 5dB SNR
        
        return hasEnoughEnergy && hasReasonableZCR && hasVoiceLikeSpectrum && hasGoodSNR
    }
}

// MARK: - Logging Extension

extension AudioDiagnostic {
    
    /// Enhanced diagnostic logging for troubleshooting
    static func logDetailedAnalysis(_ buffer: AVAudioPCMBuffer, context: String = "") {
        let analysis = analyzeAudioBuffer(buffer)
        
        let contextPrefix = context.isEmpty ? "" : "[\(context)] "
        print("\n🔬 \(contextPrefix)DETAILED AUDIO DIAGNOSTIC:")
        print(analysis.description)
        
        // Additional troubleshooting hints
        if !analysis.hasValidAudio {
            print("💡 HINT: Audio buffer appears to contain no valid audio data")
        }
        
        if analysis.isSilent {
            print("💡 HINT: Audio level too low - check microphone permissions and hardware")
        }
        
        if analysis.isClipped {
            print("⚠️ WARNING: Audio appears to be clipped - reduce input gain")
        }
        
        if !analysis.containsSpeech {
            print("💡 HINT: No speech characteristics detected - may be background noise or silence")
        }
        
        if analysis.spectralCentroid < 200 {
            print("💡 HINT: Very low spectral centroid - might be low-frequency noise")
        }
        
        if analysis.spectralCentroid > 4000 {
            print("💡 HINT: Very high spectral centroid - might be high-frequency noise or distortion")
        }
        
        print("🔬 END DIAGNOSTIC\n")
    }
}