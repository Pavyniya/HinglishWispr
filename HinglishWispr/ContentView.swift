//
//  ContentView.swift
//  HinglishWispr
//
//  Created by Praveen Kumar on 19/09/2025.
//  Main application interface for real-time voice dictation
//

import SwiftUI
import AVFoundation

struct ContentView: View {
    @StateObject private var speechCoordinator = SpeechCoordinator()
    @State private var showingLanguageSelection = false
    @State private var showingSettings = false
    @State private var showingPermissionAlert = false
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Header with language selection and settings
                headerView
                
                // Main transcription area
                transcriptionArea
                
                // Audio level indicator
                if speechCoordinator.isRecording {
                    audioLevelIndicator
                }
                
                // Control buttons
                controlButtons
                
                // Status bar
                statusBar
            }
            .navigationTitle("HinglishWispr")
            .navigationBarTitleDisplayMode(.large)
            .navigationBarItems(
                leading: languageButton,
                trailing: settingsButton
            )
        }
        .sheet(isPresented: $showingLanguageSelection) {
            LanguageSelectionView(
                selectedLanguage: $speechCoordinator.selectedLanguage,
                onLanguageSelected: { language in
                    speechCoordinator.switchLanguage(to: language)
                }
            )
        }
        .sheet(isPresented: $showingSettings) {
            SettingsView()
        }
        .alert("Microphone Permission Required", isPresented: $showingPermissionAlert) {
            Button("Settings") {
                openAppSettings()
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("Please enable microphone access in Settings to use voice recognition.")
        }
        .onReceive(speechCoordinator.$recognitionError) { error in
            if case .permissionDenied = error as? SpeechProviderError {
                showingPermissionAlert = true
            }
        }
    }
    
    // MARK: - Header View
    private var headerView: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(speechCoordinator.selectedLanguage.displayName)
                    .font(.headline)
                    .foregroundColor(.primary)
                
                Text(speechCoordinator.selectedLanguage.scriptType.displayName)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            // Connection status indicator
            connectionStatusView
        }
        .padding(.horizontal)
        .padding(.top, 8)
    }
    
    // MARK: - Connection Status View
    private var connectionStatusView: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(connectionStatusColor)
                .frame(width: 8, height: 8)
                .scaleEffect(speechCoordinator.connectionStatus == .connected ? 1.2 : 1.0)
                .animation(.easeInOut(duration: 0.5).repeatForever(autoreverses: true), 
                          value: speechCoordinator.connectionStatus == .connected)
            
            Text(speechCoordinator.connectionStatus.description)
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }
    
    private var connectionStatusColor: Color {
        switch speechCoordinator.connectionStatus {
        case .connected:
            return .green
        case .connecting:
            return .orange
        case .disconnected:
            return .red
        case .error:
            return .red
        }
    }
    
    // MARK: - Transcription Area
    private var transcriptionArea: some View {
        TranscriptionView(
            currentText: speechCoordinator.currentTranscription,
            partialText: speechCoordinator.partialTranscription,
            isRecording: speechCoordinator.isRecording,
            recognitionState: speechCoordinator.recognitionState
        )
        .padding(.horizontal)
        .padding(.top, 16)
    }
    
    // MARK: - Audio Level Indicator
    private var audioLevelIndicator: some View {
        VStack(spacing: 8) {
            Text("Audio Level")
                .font(.caption)
                .foregroundColor(.secondary)
            
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    // Background
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.gray.opacity(0.3))
                        .frame(height: 8)
                    
                    // Level indicator
                    RoundedRectangle(cornerRadius: 4)
                        .fill(audioLevelColor)
                        .frame(width: geometry.size.width * CGFloat(speechCoordinator.audioLevel), height: 8)
                        .animation(.easeInOut(duration: 0.1), value: speechCoordinator.audioLevel)
                }
            }
            .frame(height: 8)
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
    }
    
    private var audioLevelColor: Color {
        let level = speechCoordinator.audioLevel
        if level < 0.3 {
            return .green
        } else if level < 0.7 {
            return .orange
        } else {
            return .red
        }
    }
    
    // MARK: - Control Buttons
    private var controlButtons: some View {
        HStack(spacing: 24) {
            // Clear button
            Button(action: {
                speechCoordinator.clearTranscription()
            }) {
                VStack {
                    Image(systemName: "trash")
                        .font(.title2)
                    Text("Clear")
                        .font(.caption)
                }
            }
            .foregroundColor(.secondary)
            .disabled(speechCoordinator.currentTranscription.isEmpty && speechCoordinator.partialTranscription.isEmpty)
            
            // Main record button
            Button(action: {
                if speechCoordinator.isRecording {
                    speechCoordinator.stopRecognition()
                } else {
                    speechCoordinator.startRecognition()
                }
            }) {
                ZStack {
                    Circle()
                        .fill(speechCoordinator.isRecording ? Color.red : Color.blue)
                        .frame(width: 80, height: 80)
                        .scaleEffect(speechCoordinator.isRecording ? 1.1 : 1.0)
                        .animation(.easeInOut(duration: 0.2), value: speechCoordinator.isRecording)
                    
                    Image(systemName: speechCoordinator.isRecording ? "stop.fill" : "mic.fill")
                        .font(.title)
                        .foregroundColor(.white)
                }
            }
            .shadow(radius: speechCoordinator.isRecording ? 8 : 4)
            
            // Share button
            Button(action: {
                shareTranscription()
            }) {
                VStack {
                    Image(systemName: "square.and.arrow.up")
                        .font(.title2)
                    Text("Share")
                        .font(.caption)
                }
            }
            .foregroundColor(.secondary)
            .disabled(speechCoordinator.currentTranscription.isEmpty)
        }
        .padding(.vertical, 20)
    }
    
    // MARK: - Status Bar
    private var statusBar: some View {
        HStack {
            // Recognition state
            HStack(spacing: 4) {
                Image(systemName: recognitionStateIcon)
                    .foregroundColor(recognitionStateColor)
                Text(speechCoordinator.recognitionState.description)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            // Word count
            if !speechCoordinator.currentTranscription.isEmpty || !speechCoordinator.partialTranscription.isEmpty {
                Text("\(wordCount) words")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.horizontal)
        .padding(.bottom, 8)
    }
    
    // MARK: - Navigation Bar Items
    private var languageButton: some View {
        Button(action: {
            showingLanguageSelection = true
        }) {
            HStack(spacing: 4) {
                Text(speechCoordinator.selectedLanguage.flagEmoji)
                Text(speechCoordinator.selectedLanguage.shortName)
                    .font(.caption)
            }
        }
    }
    
    private var settingsButton: some View {
        Button(action: {
            showingSettings = true
        }) {
            Image(systemName: "gear")
        }
    }
    
    // MARK: - Computed Properties
    private var wordCount: Int {
        let combinedText = speechCoordinator.currentTranscription + " " + speechCoordinator.partialTranscription
        return combinedText
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .count
    }
    
    private var recognitionStateIcon: String {
        switch speechCoordinator.recognitionState {
        case .idle:
            return "sleep"
        case .starting:
            return "clock"
        case .listening:
            return "waveform"
        case .processing:
            return "gear"
        case .stopping:
            return "stop.circle"
        case .error:
            return "exclamationmark.triangle"
        }
    }
    
    private var recognitionStateColor: Color {
        switch speechCoordinator.recognitionState {
        case .idle:
            return .gray
        case .starting, .stopping:
            return .orange
        case .listening:
            return .green
        case .processing:
            return .blue
        case .error:
            return .red
        }
    }
    
    // MARK: - Helper Methods
    private func shareTranscription() {
        let text = speechCoordinator.currentTranscription
        let activityController = UIActivityViewController(
            activityItems: [text],
            applicationActivities: nil
        )
        
        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let window = windowScene.windows.first {
            window.rootViewController?.present(activityController, animated: true)
        }
    }
    
    private func openAppSettings() {
        if let settingsUrl = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(settingsUrl)
        }
    }
}


// MARK: - Preview

#Preview {
    ContentView()
}
