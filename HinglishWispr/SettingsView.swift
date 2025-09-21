//
//  SettingsView.swift
//  HinglishWispr
//
//  Created on 19/09/2025
//  Real-time voice dictation for Hindi, Hinglish, and Punjabi speech
//

import SwiftUI
#if os(iOS)
import UIKit
#endif

struct SettingsView: View {
    @Environment(\.presentationMode) var presentationMode
    @StateObject private var config = EnvironmentConfig.shared
    
    @State private var showingAbout = false
    @State private var showingDebugInfo = false
    @State private var showingConfigExport = false
    
    var body: some View {
        NavigationView {
            Form {
                // Audio Settings
                audioSettingsSection
                
                // Recognition Settings
                recognitionSettingsSection
                
                // Privacy & Data
                privacySection
                
                // Developer Options (if debug mode)
                if config.isDevelopment {
                    developerSection
                }
                
                // About & Support
                aboutSection
            }
            .navigationTitle("Settings")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.large)
            #endif
            .navigationBarItems(trailing: Button("Done") {
                presentationMode.wrappedValue.dismiss()
            })
        }
        .sheet(isPresented: $showingAbout) {
            AboutView()
        }
        .sheet(isPresented: $showingDebugInfo) {
            DebugInfoView()
        }
        .sheet(isPresented: $showingConfigExport) {
            ConfigExportView()
        }
    }
    
    // MARK: - Audio Settings Section
    private var audioSettingsSection: some View {
        Section {
            // Audio Quality
            HStack {
                Label("Audio Quality", systemImage: "waveform")
                Spacer()
                Picker("Audio Quality", selection: .constant("High")) {
                    Text("Low (8kHz)").tag("Low")
                    Text("Standard (16kHz)").tag("Standard")
                    Text("High (44kHz)").tag("High")
                }
                .pickerStyle(MenuPickerStyle())
            }
            
            // Auto-Adjust Volume
            Toggle(isOn: .constant(true)) {
                Label("Auto-Adjust Volume", systemImage: "speaker.wave.2")
            }
            
            // Noise Reduction
            Toggle(isOn: .constant(false)) {
                Label("Noise Reduction", systemImage: "mic.badge.xmark")
            }
            
            // Background Recording
            Toggle(isOn: .constant(false)) {
                Label("Background Recording", systemImage: "app.badge")
            }
            
        } header: {
            Text("Audio")
        } footer: {
            Text("Higher audio quality may consume more battery and data.")
        }
    }
    
    // MARK: - Recognition Settings Section
    private var recognitionSettingsSection: some View {
        Section {
            // Provider Override
            HStack {
                Label("Provider", systemImage: "dot.radiowaves.left.and.right")
                Spacer()
                Picker("Provider", selection: providerOverrideBinding) {
                    Text("System Default").tag("")
                    Text("Apple Speech").tag(SpeechProviderType.apple.rawValue)
                    Text("Google Cloud").tag(SpeechProviderType.google.rawValue)
                    Text("Reverie API").tag(SpeechProviderType.reverie.rawValue)
                }
                .pickerStyle(MenuPickerStyle())
            }
            Text("Choose which recognizer to use. Apple enables low-latency interim results.")
                .font(.caption)
                .foregroundColor(.secondary)
            
            // Romanization
            Toggle(isOn: romanizationEnabledBinding) {
                Label("Romanize Output (Hinglish)", systemImage: "character.cursor.ibeam")
            }
            
            HStack {
                Label("Romanization Style", systemImage: "textformat.abc")
                Spacer()
                Picker("Style", selection: romanizationStyleBinding) {
                    Text("Hinglish").tag("hinglish")
                    Text("Vanilla Latin").tag("vanilla")
                }
                .pickerStyle(MenuPickerStyle())
            }
            
            Toggle(isOn: romanizationLowercaseBinding) {
                Label("Lowercase Output", systemImage: "textformat.size.smaller")
            }
            
            // Auto-Punctuation
            Toggle(isOn: .constant(config.enableAutomaticPunctuation)) {
                Label("Automatic Punctuation", systemImage: "textformat")
            }
            
            // Profanity Filter
            Toggle(isOn: .constant(config.enableProfanityFilter)) {
                Label("Profanity Filter", systemImage: "exclamationmark.shield")
            }
            
            // Partial Results
            Toggle(isOn: .constant(config.enablePartialResults)) {
                Label("Show Partial Results", systemImage: "text.cursor")
            }
            
            // Recognition Timeout
            HStack {
                Label("Recognition Timeout", systemImage: "clock")
                Spacer()
                Text("\(Int(config.recognitionTimeoutSeconds))s")
                    .foregroundColor(.secondary)
            }
            
            // Language Auto-Detection
            Toggle(isOn: .constant(false)) {
                Label("Auto-Detect Language", systemImage: "globe.badge.chevron.backward")
            }
            
        } header: {
            Text("Speech Recognition")
        } footer: {
            Text("Provider override and romanization settings are applied on next start. Stop/Start recording to apply.")
        }
    }

    // MARK: - Bindings
    private var providerOverrideBinding: Binding<String> {
        Binding(
            get: { config.preferredProviderOverride?.rawValue ?? "" },
            set: { newVal in
                config.updateValue(newVal, for: "PreferredProviderOverride")
            }
        )
    }
    
    private var romanizationEnabledBinding: Binding<Bool> {
        Binding(
            get: { config.enableRomanizationOutput },
            set: { config.updateValue($0, for: "EnableRomanizationOutput") }
        )
    }
    
    private var romanizationStyleBinding: Binding<String> {
        Binding(
            get: { config.romanizationStyle.rawValue },
            set: { config.updateValue($0, for: "RomanizationStyle") }
        )
    }
    
    private var romanizationLowercaseBinding: Binding<Bool> {
        Binding(
            get: { config.romanizeLowercaseOutput },
            set: { config.updateValue($0, for: "RomanizeLowercaseOutput") }
        )
    }
    
    // MARK: - Privacy Section
    private var privacySection: some View {
        Section {
            // Analytics
            Toggle(isOn: .constant(config.enableAnalytics)) {
                Label("Share Analytics", systemImage: "chart.bar")
            }
            
            // Crash Reports
            Toggle(isOn: .constant(config.enableCrashReporting)) {
                Label("Send Crash Reports", systemImage: "exclamationmark.triangle")
            }
            
            // Data Retention
            HStack {
                Label("Clear Session History", systemImage: "trash")
                    .foregroundColor(.red)
                Spacer()
            }
            .onTapGesture {
                clearSessionHistory()
            }
            
            // Export Data
            HStack {
                Label("Export My Data", systemImage: "square.and.arrow.up")
                Spacer()
            }
            .onTapGesture {
                exportUserData()
            }
            
        } header: {
            Text("Privacy & Data")
        } footer: {
            Text("We respect your privacy. Analytics and crash reports help improve the app without compromising your personal data.")
        }
    }
    
    // MARK: - Developer Section
    private var developerSection: some View {
        Section {
            // Debug Logging
            Toggle(isOn: .constant(config.enableDebugLogging)) {
                Label("Debug Logging", systemImage: "terminal")
            }
            
            // Show Debug Info
            HStack {
                Label("Debug Information", systemImage: "info.circle")
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundColor(.secondary)
                    .font(.caption)
            }
            .onTapGesture {
                showingDebugInfo = true
            }
            
            // Export Configuration
            HStack {
                Label("Export Configuration", systemImage: "gear.badge.questionmark")
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundColor(.secondary)
                    .font(.caption)
            }
            .onTapGesture {
                showingConfigExport = true
            }
            
            // Feature Flags
            NavigationLink(destination: FeatureFlagsView()) {
                Label("Feature Flags", systemImage: "flag")
            }
            
        } header: {
            Text("Developer Options")
        } footer: {
            Text("These options are only available in debug builds.")
        }
    }
    
    // MARK: - About Section
    private var aboutSection: some View {
        Section {
            // Version Info
            HStack {
                Label("Version", systemImage: "info.circle")
                Spacer()
                VStack(alignment: .trailing) {
                    Text(config.appVersion)
                        .fontWeight(.medium)
                    Text("Build \(config.buildNumber)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            
            // About
            HStack {
                Label("About HinglishWispr", systemImage: "questionmark.circle")
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundColor(.secondary)
                    .font(.caption)
            }
            .onTapGesture {
                showingAbout = true
            }
            
            // Support
            HStack {
                Label("Support & Feedback", systemImage: "envelope")
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundColor(.secondary)
                    .font(.caption)
            }
            .onTapGesture {
                openSupport()
            }
            
            // Rate App
            HStack {
                Label("Rate on App Store", systemImage: "star")
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundColor(.secondary)
                    .font(.caption)
            }
            .onTapGesture {
                rateApp()
            }
            
            // Privacy Policy
            HStack {
                Label("Privacy Policy", systemImage: "hand.raised")
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundColor(.secondary)
                    .font(.caption)
            }
            .onTapGesture {
                openPrivacyPolicy()
            }
            
        } header: {
            Text("About & Support")
        }
    }
    
    // MARK: - Helper Methods
    
    private func clearSessionHistory() {
        #if os(iOS)
        // Show confirmation alert
        let alert = UIAlertController(
            title: "Clear Session History",
            message: "This will permanently delete all your transcription history. This action cannot be undone.",
            preferredStyle: .alert
        )
        
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Clear", style: .destructive) { _ in
            // Clear the session history
            UserDefaults.standard.removeObject(forKey: "TranscriptionSessions")
            
            // Show success feedback
            let successAlert = UIAlertController(
                title: "History Cleared",
                message: "Your transcription history has been cleared.",
                preferredStyle: .alert
            )
            successAlert.addAction(UIAlertAction(title: "OK", style: .default))
            
            if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
               let window = windowScene.windows.first {
                window.rootViewController?.present(successAlert, animated: true)
            }
        })
        
        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let window = windowScene.windows.first {
            window.rootViewController?.present(alert, animated: true)
        }
        #endif
    }
    
    private func exportUserData() {
        // Create export data
        let exportData: [String: Any] = [
            "app_version": config.appVersion,
            "build_number": config.buildNumber,
            "export_date": ISO8601DateFormatter().string(from: Date()),
            "settings": [
                "enable_analytics": config.enableAnalytics,
                "enable_crash_reporting": config.enableCrashReporting,
                "enable_automatic_punctuation": config.enableAutomaticPunctuation,
                "enable_profanity_filter": config.enableProfanityFilter
            ]
        ]
        
        do {
            let jsonData = try JSONSerialization.data(withJSONObject: exportData, options: .prettyPrinted)
            let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("hinglishwispr_data.json")
            try jsonData.write(to: tempURL)
            
            #if os(iOS)
            let activityVC = UIActivityViewController(activityItems: [tempURL], applicationActivities: nil)
            
            if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
               let window = windowScene.windows.first {
                window.rootViewController?.present(activityVC, animated: true)
            }
            #endif
        } catch {
            print("Failed to export user data: \(error)")
        }
    }
    
    private func openSupport() {
        if let url = URL(string: "mailto:support@hinglishwispr.app?subject=HinglishWispr%20Support") {
            #if os(iOS)
            UIApplication.shared.open(url)
            #endif
        }
    }
    
    private func rateApp() {
        if let url = URL(string: "https://apps.apple.com/app/hinglishwispr/id123456789") {
            #if os(iOS)
            UIApplication.shared.open(url)
            #endif
        }
    }
    
    private func openPrivacyPolicy() {
        if let url = URL(string: "https://hinglishwispr.app/privacy") {
            #if os(iOS)
            UIApplication.shared.open(url)
            #endif
        }
    }
}

// MARK: - About View

struct AboutView: View {
    @Environment(\.presentationMode) var presentationMode
    
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // App Icon and Name
                    HStack {
                        Image(systemName: "waveform.and.mic")
                            .font(.system(size: 48))
                            .foregroundColor(.blue)
                        
                        VStack(alignment: .leading) {
                            Text("HinglishWispr")
                                .font(.title2)
                                .fontWeight(.bold)
                            
                            Text("Voice Dictation for Indian Languages")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                        }
                        
                        Spacer()
                    }
                    
                    // Description
                    Text("HinglishWispr is an advanced voice dictation app designed specifically for Indian languages including Hindi, Hinglish, Punjabi, Gujarati, and Marathi. Our app uses state-of-the-art speech recognition technology to provide accurate transcription of your voice in real-time.")
                        .font(.body)
                    
                    // Features
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Features")
                            .font(.headline)
                        
                        FeatureItem(icon: "mic.fill", title: "Real-time Transcription", description: "Live voice-to-text conversion")
                        FeatureItem(icon: "globe", title: "Multi-language Support", description: "Hindi, English, Punjabi, and more")
                        FeatureItem(icon: "waveform", title: "Smart Audio Processing", description: "Advanced noise reduction and enhancement")
                        FeatureItem(icon: "textformat", title: "Auto-punctuation", description: "Intelligent punctuation insertion")
                        FeatureItem(icon: "square.and.arrow.up", title: "Easy Sharing", description: "Share transcriptions instantly")
                    }
                    
                    // Credits
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Powered by")
                            .font(.headline)
                        
                        Text("• Google Cloud Speech-to-Text")
                        Text("• Reverie Language Technologies")
                        Text("• Apple Speech Recognition Framework")
                    }
                    .font(.caption)
                    .foregroundColor(.secondary)
                    
                    Spacer()
                }
                .padding()
            }
            .navigationTitle("About")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.large)
            #endif
            .navigationBarItems(trailing: Button("Done") {
                presentationMode.wrappedValue.dismiss()
            })
        }
    }
}

struct FeatureItem: View {
    let icon: String
    let title: String
    let description: String
    
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .foregroundColor(.blue)
                .frame(width: 20)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline)
                    .fontWeight(.medium)
                
                Text(description)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
    }
}

// MARK: - Debug Info View

struct DebugInfoView: View {
    @Environment(\.presentationMode) var presentationMode
    private let config = EnvironmentConfig.shared
    
    var body: some View {
        NavigationView {
            Form {
                Section("Build Information") {
                    InfoRow(title: "Version", value: config.appVersion)
                    InfoRow(title: "Build", value: config.buildNumber)
                    InfoRow(title: "Configuration", value: config.buildConfiguration.description)
                }
                
                Section("Audio Configuration") {
                    InfoRow(title: "Sample Rate", value: "\(config.audioSampleRate) Hz")
                    InfoRow(title: "Channels", value: "\(config.audioChannels)")
                    InfoRow(title: "Bit Depth", value: "\(config.audioBitDepth) bit")
                    InfoRow(title: "Buffer Size", value: "\(config.audioBufferSize)")
                }
                
                Section("Network Configuration") {
                    InfoRow(title: "Timeout", value: "\(Int(config.networkTimeoutSeconds))s")
                    InfoRow(title: "Max Retries", value: "\(config.maxRetryAttempts)")
                    InfoRow(title: "Retry Delay", value: "\(config.retryDelaySeconds)s")
                }
                
                Section("API Status") {
                    InfoRow(title: "Google API", value: config.googleCloudAPIKey.isEmpty ? "Not Configured" : "Configured")
                    InfoRow(title: "Reverie API", value: config.reverieAPIKey.isEmpty ? "Not Configured" : "Configured")
                }
            }
            .navigationTitle("Debug Info")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.large)
            #endif
            .navigationBarItems(trailing: Button("Done") {
                presentationMode.wrappedValue.dismiss()
            })
        }
    }
}

// MARK: - Config Export View

struct ConfigExportView: View {
    @Environment(\.presentationMode) var presentationMode
    private let config = EnvironmentConfig.shared
    
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Configuration Export")
                        .font(.title2)
                        .fontWeight(.bold)
                    
                    Text("This is the current app configuration (sensitive data hidden):")
                        .font(.body)
                        .foregroundColor(.secondary)
                    
                    ScrollView {
                        Text(formatConfiguration())
                            .font(.system(.caption, design: .monospaced))
                            .padding()
                            .background(Color.gray.opacity(0.1))
                            .cornerRadius(8)
                    }
                    .frame(maxHeight: 300)
                    
                    Button("Share Configuration") {
                        shareConfiguration()
                    }
                    .buttonStyle(.borderedProminent)
                    .frame(maxWidth: .infinity)
                    
                    Spacer()
                }
                .padding()
            }
            .navigationTitle("Export Config")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.large)
            #endif
            .navigationBarItems(trailing: Button("Done") {
                presentationMode.wrappedValue.dismiss()
            })
        }
    }
    
    private func formatConfiguration() -> String {
        let exportConfig = config.exportConfiguration()
        guard let jsonData = try? JSONSerialization.data(withJSONObject: exportConfig, options: .prettyPrinted),
              let jsonString = String(data: jsonData, encoding: .utf8) else {
            return "Failed to export configuration"
        }
        return jsonString
    }
    
    private func shareConfiguration() {
        #if os(iOS)
        let configString = formatConfiguration()
        let activityVC = UIActivityViewController(activityItems: [configString], applicationActivities: nil)
        
        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let window = windowScene.windows.first {
            window.rootViewController?.present(activityVC, animated: true)
        }
        #endif
    }
}

// MARK: - Feature Flags View

struct FeatureFlagsView: View {
    @StateObject private var config = EnvironmentConfig.shared
    
    var body: some View {
        Form {
            Section {
                ForEach(EnvironmentConfig.FeatureFlag.allCases, id: \.rawValue) { flag in
                    Toggle(isOn: binding(for: flag)) {
                        VStack(alignment: .leading) {
                            Text(flag.displayName)
                                .font(.headline)
                            Text(flag.description)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }
            } header: {
                Text("Experimental Features")
            } footer: {
                Text("These features are experimental and may not work as expected.")
            }
        }
        .navigationTitle("Feature Flags")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.large)
        #endif
    }
    
    private func binding(for flag: EnvironmentConfig.FeatureFlag) -> Binding<Bool> {
        return Binding(
            get: { config.isFeatureEnabled(flag) },
            set: { config.setFeature(flag, enabled: $0) }
        )
    }
}

// MARK: - Extensions

extension EnvironmentConfig.FeatureFlag: CaseIterable {
    static var allCases: [EnvironmentConfig.FeatureFlag] {
        return [
            .experimentalLanguageDetection,
            .advancedAudioProcessing,
            .offlineMode,
            .speakerDiarization,
            .realTimeTranslation
        ]
    }
    
    var displayName: String {
        switch self {
        case .experimentalLanguageDetection: return "Auto Language Detection"
        case .advancedAudioProcessing: return "Advanced Audio Processing"
        case .offlineMode: return "Offline Mode"
        case .speakerDiarization: return "Speaker Identification"
        case .realTimeTranslation: return "Real-time Translation"
        }
    }
    
    var description: String {
        switch self {
        case .experimentalLanguageDetection: return "Automatically detect the spoken language"
        case .advancedAudioProcessing: return "Enhanced noise reduction and audio quality"
        case .offlineMode: return "Work without internet connection"
        case .speakerDiarization: return "Identify different speakers in conversation"
        case .realTimeTranslation: return "Translate speech in real-time"
        }
    }
}

// MARK: - Preview

struct SettingsView_Previews: PreviewProvider {
    static var previews: some View {
        SettingsView()
    }
}