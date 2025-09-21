//
//  AudioFormat.swift
//  HinglishWispr
//
//  Created on 19/09/2025
//  Real-time voice dictation for Hindi, Hinglish, and Punjabi speech
//

import Foundation
import AVFoundation

/// Configuration for audio format settings
struct AudioFormat {
    let sampleRate: Double
    let channels: UInt32
    let bitDepth: Int
    let encoding: AudioEncoding
    let bufferSize: Int
    
    /// Default audio format optimized for speech recognition
    static let speechOptimized = AudioFormat(
        sampleRate: 16000,  // 16kHz is optimal for speech
        channels: 1,        // Mono audio
        bitDepth: 16,       // 16-bit PCM
        encoding: .pcm,
        bufferSize: 1024
    )
    
    /// High quality audio format
    static let highQuality = AudioFormat(
        sampleRate: 44100,
        channels: 2,
        bitDepth: 24,
        encoding: .pcm,
        bufferSize: 2048
    )
    
    /// Low bandwidth format for network optimization
    static let lowBandwidth = AudioFormat(
        sampleRate: 8000,
        channels: 1,
        bitDepth: 8,
        encoding: .mulaw,
        bufferSize: 512
    )
}

/// Audio encoding formats
enum AudioEncoding: String, CaseIterable {
    case pcm = "pcm"
    case mulaw = "mulaw"
    case alaw = "alaw"
    case flac = "flac"
    case opus = "opus"
    
    var displayName: String {
        switch self {
        case .pcm: return "PCM"
        case .mulaw: return "μ-law"
        case .alaw: return "A-law"
        case .flac: return "FLAC"
        case .opus: return "Opus"
        }
    }
    
    var fileExtension: String {
        switch self {
        case .pcm: return "wav"
        case .mulaw, .alaw: return "au"
        case .flac: return "flac"
        case .opus: return "opus"
        }
    }
}

/// Audio chunk for streaming processing
struct AudioChunk {
    let data: Data
    let timestamp: Date
    let sequenceNumber: Int
    let sampleRate: Double
    let channels: UInt32
    let bitDepth: Int
    let duration: TimeInterval
    
    /// Creates an audio chunk from PCM buffer
    init(from buffer: AVAudioPCMBuffer, sequenceNumber: Int) {
        self.data = AudioChunk.pcmBufferToData(buffer) ?? Data()
        self.timestamp = Date()
        self.sequenceNumber = sequenceNumber
        self.sampleRate = buffer.format.sampleRate
        self.channels = buffer.format.channelCount
        self.bitDepth = Int(buffer.format.commonFormat.rawValue * 8)
        self.duration = Double(buffer.frameLength) / buffer.format.sampleRate
    }
    
    /// Creates an audio chunk with raw data
    init(data: Data, sequenceNumber: Int, format: AudioFormat) {
        self.data = data
        self.timestamp = Date()
        self.sequenceNumber = sequenceNumber
        self.sampleRate = format.sampleRate
        self.channels = format.channels
        self.bitDepth = format.bitDepth
        
        // Calculate duration based on data size and format
        let bytesPerSample = format.bitDepth / 8
        let totalSamples = data.count / (bytesPerSample * Int(format.channels))
        self.duration = Double(totalSamples) / format.sampleRate
    }
    
    /// Converts AVAudioPCMBuffer to Data
    private static func pcmBufferToData(_ buffer: AVAudioPCMBuffer) -> Data? {
        guard let channelData = buffer.int16ChannelData else { return nil }
        
        let frameLength = Int(buffer.frameLength)
        let channelCount = Int(buffer.format.channelCount)
        
        var data = Data()
        
        for frame in 0..<frameLength {
            for channel in 0..<channelCount {
                let sample = channelData[channel][frame]
                data.append(contentsOf: withUnsafeBytes(of: sample.littleEndian) { Array($0) })
            }
        }
        
        return data
    }
    
    /// Size of the audio chunk in bytes
    var sizeInBytes: Int {
        return data.count
    }
    
    /// Size of the audio chunk in kilobytes
    var sizeInKB: Double {
        return Double(sizeInBytes) / 1024.0
    }
}

/// Audio quality metrics
struct AudioQualityMetrics {
    let signalToNoiseRatio: Float
    let dynamicRange: Float
    let frequencyResponse: [Float: Float]  // Frequency -> Amplitude mapping
    let totalHarmonicDistortion: Float
    let clippingPercentage: Float
    
    /// Indicates if the audio quality is sufficient for speech recognition
    var isSuitableForSpeechRecognition: Bool {
        return signalToNoiseRatio > 10.0 &&  // At least 10dB SNR
               clippingPercentage < 0.01 &&   // Less than 1% clipping
               totalHarmonicDistortion < 0.1   // Less than 10% THD
    }
    
    /// Overall quality score (0-100)
    var qualityScore: Int {
        var score = 0
        
        // SNR contribution (40 points max)
        score += min(40, Int(signalToNoiseRatio * 2))
        
        // Dynamic range contribution (30 points max)
        score += min(30, Int(dynamicRange))
        
        // Clipping penalty
        score -= Int(clippingPercentage * 1000)
        
        // THD penalty
        score -= Int(totalHarmonicDistortion * 100)
        
        return max(0, min(100, score))
    }
}

/// Extension for audio format utilities
extension AudioFormat {
    /// Creates AVAudioFormat from AudioFormat configuration
    func toAVAudioFormat() -> AVAudioFormat? {
        let commonFormat: AVAudioCommonFormat
        
        switch bitDepth {
        case 16:
            commonFormat = .pcmFormatInt16
        case 32:
            commonFormat = .pcmFormatInt32
        default:
            commonFormat = .pcmFormatFloat32
        }
        
        return AVAudioFormat(
            commonFormat: commonFormat,
            sampleRate: sampleRate,
            channels: channels,
            interleaved: false
        )
    }
    
    /// Calculates the number of bytes per second for this format
    var bytesPerSecond: Int {
        return Int(sampleRate) * Int(channels) * (bitDepth / 8)
    }
    
    /// Calculates buffer duration in seconds
    var bufferDuration: TimeInterval {
        let samplesPerBuffer = bufferSize
        return TimeInterval(samplesPerBuffer) / sampleRate
    }
    
    /// Validates if the format is supported by the system
    var isSupported: Bool {
        guard let avFormat = toAVAudioFormat() else { return false }
        return avFormat.channelCount <= 2 && 
               sampleRate >= 8000 && 
               sampleRate <= 48000
    }
}

/// Audio processing utilities
struct AudioUtils {
    /// Converts audio data to WAV format with header
    static func createWAVFile(from pcmData: Data, format: AudioFormat) -> Data {
        let sampleRate = UInt32(format.sampleRate)
        let channels = UInt16(format.channels)
        let bitsPerSample = UInt16(format.bitDepth)
        
        var wavHeader = Data()
        
        // RIFF header
        wavHeader.append("RIFF".data(using: .ascii)!)
        var fileSize = UInt32(36 + pcmData.count).littleEndian
        wavHeader.append(Data(bytes: &fileSize, count: 4))
        wavHeader.append("WAVE".data(using: .ascii)!)
        
        // fmt chunk
        wavHeader.append("fmt ".data(using: .ascii)!)
        var fmtSize: UInt32 = 16
        var fmtSizeLE = fmtSize.littleEndian
        wavHeader.append(Data(bytes: &fmtSizeLE, count: 4))
        var audioFormat: UInt16 = 1 // PCM
        var audioFormatLE = audioFormat.littleEndian
        wavHeader.append(Data(bytes: &audioFormatLE, count: 2))
        var channelsLE = channels.littleEndian
        wavHeader.append(Data(bytes: &channelsLE, count: 2))
        var sampleRateLE = sampleRate.littleEndian
        wavHeader.append(Data(bytes: &sampleRateLE, count: 4))
        var byteRate = (sampleRate * UInt32(channels) * UInt32(bitsPerSample) / 8).littleEndian
        wavHeader.append(Data(bytes: &byteRate, count: 4))
        var blockAlign = (channels * bitsPerSample / 8).littleEndian
        wavHeader.append(Data(bytes: &blockAlign, count: 2))
        var bitsPerSampleLE = bitsPerSample.littleEndian
        wavHeader.append(Data(bytes: &bitsPerSampleLE, count: 2))
        
        // data chunk
        wavHeader.append("data".data(using: .ascii)!)
        var dataSize = UInt32(pcmData.count).littleEndian
        wavHeader.append(Data(bytes: &dataSize, count: 4))
        
        return wavHeader + pcmData
    }
    
    /// Applies basic noise reduction to audio data
    static func applyNoiseReduction(to audioData: Data, threshold: Float = 0.1) -> Data {
        // This is a simplified noise gate implementation
        // In a production app, you'd use more sophisticated noise reduction
        
        let samples = audioData.withUnsafeBytes { bytes in
            bytes.bindMemory(to: Int16.self)
        }
        
        var processedData = Data()
        
        for sample in samples {
            let normalizedSample = Float(sample) / Float(Int16.max)
            let processedSample: Int16
            
            if abs(normalizedSample) < threshold {
                processedSample = 0  // Apply noise gate
            } else {
                processedSample = sample
            }
            
            processedData.append(contentsOf: withUnsafeBytes(of: processedSample.littleEndian) { Array($0) })
        }
        
        return processedData
    }
    
    /// Normalizes audio volume
    static func normalizeVolume(audioData: Data, targetLevel: Float = 0.8) -> Data {
        let samples = audioData.withUnsafeBytes { bytes in
            bytes.bindMemory(to: Int16.self)
        }
        
        // Find peak amplitude
        let peak = samples.map { abs(Float($0)) }.max() ?? 1.0
        let gain = (targetLevel * Float(Int16.max)) / peak
        
        var normalizedData = Data()
        
        for sample in samples {
            let normalizedSample = Int16(Float(sample) * gain)
            normalizedData.append(contentsOf: withUnsafeBytes(of: normalizedSample.littleEndian) { Array($0) })
        }
        
        return normalizedData
    }
}