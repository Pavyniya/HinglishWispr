//
//  TranscriptionView.swift
//  HinglishWispr
//
//  Created on 19/09/2025
//  Real-time voice dictation for Hindi, Hinglish, and Punjabi speech
//

import SwiftUI
#if os(iOS)
import UIKit
#endif

struct TranscriptionView: View {
    let currentText: String
    let partialText: String
    let isRecording: Bool
    let recognitionState: RecognitionState
    
    @State private var scrollViewReader: ScrollViewProxy?
    @State private var showingTextActions = false
    @State private var selectedText: String = ""
    
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Header with status
            headerView
            
            // Main transcription display
            transcriptionScrollView
            
            // Text actions (if text is selected)
            if showingTextActions {
                textActionsView
            }
        }
    }
    
    // MARK: - Header View
    private var headerView: some View {
        HStack {
            VStack(alignment: .leading) {
                Text("Transcription")
                    .font(.headline)
                    .foregroundColor(.primary)
                
                if !currentText.isEmpty || !partialText.isEmpty {
                    Text("\(wordCount) words")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            
            Spacer()
            
            // Recording indicator
            if isRecording {
                recordingIndicator
            }
        }
    }
    
    private var recordingIndicator: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(Color.red)
                .frame(width: 8, height: 8)
                .scaleEffect(isRecording ? 1.5 : 1.0)
                .animation(.easeInOut(duration: 0.5).repeatForever(autoreverses: true), value: isRecording)
            
            Text(recognitionState.description)
                .font(.caption)
                .foregroundColor(.red)
                .fontWeight(.medium)
        }
    }
    
    // MARK: - Transcription Scroll View
    private var transcriptionScrollView: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if currentText.isEmpty && partialText.isEmpty {
                        placeholderView
                    } else {
                        transcriptionContent
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
                .id("transcriptionContent")
            }
            .frame(minHeight: 200, maxHeight: .infinity)
            .background(backgroundColor)
            .cornerRadius(12)
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(borderColor, lineWidth: 1)
            )
            .onAppear {
                scrollViewReader = proxy
            }
            .onChange(of: currentText) { _ in
                withAnimation(.easeOut(duration: 0.3)) {
                    proxy.scrollTo("transcriptionContent", anchor: .bottom)
                }
            }
            .onChange(of: partialText) { _ in
                withAnimation(.easeOut(duration: 0.2)) {
                    proxy.scrollTo("transcriptionContent", anchor: .bottom)
                }
            }
        }
    }
    
    private var backgroundColor: Color {
        if isRecording {
            return Color.gray.opacity(0.1)
        } else {
            return Color.white
        }
    }
    
    private var borderColor: Color {
        switch recognitionState {
        case .listening:
            return Color.red.opacity(0.5)
        case .processing:
            return Color.orange.opacity(0.5)
        case .error:
            return Color.red
        default:
            return Color.gray
        }
    }
    
    // MARK: - Placeholder View
    private var placeholderView: some View {
        VStack(spacing: 15) {
            Image(systemName: "mic.circle")
                .font(.system(size: 48))
                .foregroundColor(.gray)
                .opacity(0.6)
            
            Text(placeholderText)
                .font(.body)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            
            if !isRecording {
                Text("Tap the microphone to start")
                    .font(.caption)
                    .foregroundColor(.gray)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
    
    private var placeholderText: String {
        if isRecording {
            switch recognitionState {
            case .starting:
                return "Initializing voice recognition..."
            case .listening:
                return "Listening... Start speaking"
            case .processing:
                return "Processing your speech..."
            case .stopping:
                return "Finalizing transcription..."
            case .error:
                return "Error occurred during recognition"
            default:
                return "Ready to listen"
            }
        } else {
            return "Your voice transcription will appear here"
        }
    }
    
    // MARK: - Transcription Content
    private var transcriptionContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Final transcribed text
            if !currentText.isEmpty {
                if #available(iOS 15.0, *) {
                    Text(currentText)
                        .font(.body)
                        .foregroundColor(.primary)
                        .textSelection(.enabled)
                        .contextMenu {
                            contextMenuButtons(for: currentText)
                        }
                } else {
                    Text(currentText)
                        .font(.body)
                        .foregroundColor(.primary)
                        .contextMenu {
                            contextMenuButtons(for: currentText)
                        }
                }
            }
            
            // Partial/interim text
            if !partialText.isEmpty && partialText != currentText {
                Text(partialText)
                    .font(.body)
                    .foregroundColor(.secondary)
                    .italic()
                    .opacity(0.8)
                    .animation(.easeInOut(duration: 0.2), value: partialText)
            }
            
            // Typing indicator when processing
            if recognitionState == .processing {
                typingIndicator
            }
        }
    }
    
    private var typingIndicator: some View {
        HStack(spacing: 4) {
            ForEach(0..<3) { index in
                Circle()
                    .fill(Color.blue)
                    .frame(width: 6, height: 6)
                    .scaleEffect(animationScale)
                    .animation(
                        .easeInOut(duration: 0.6)
                        .repeatForever()
                        .delay(Double(index) * 0.2),
                        value: animationScale
                    )
            }
            
            Text("Processing...")
                .font(.caption)
                .foregroundColor(.blue)
                .padding(.leading, 4)
        }
        .onAppear {
            animationScale = 1.3
        }
        .onDisappear {
            animationScale = 1.0
        }
    }
    
    @State private var animationScale: CGFloat = 1.0
    
    // MARK: - Context Menu
    private func contextMenuButtons(for text: String) -> some View {
        Group {
            Button(action: {
                #if os(iOS)
                UIPasteboard.general.string = text
                #endif
            }) {
                Label("Copy", systemImage: "doc.on.doc")
            }
            
            Button(action: {
                shareText(text)
            }) {
                Label("Share", systemImage: "square.and.arrow.up")
            }
            
            Button(action: {
                selectedText = text
                showingTextActions = true
            }) {
                Label("More Actions", systemImage: "ellipsis.circle")
            }
        }
    }
    
    // MARK: - Text Actions View
    private var textActionsView: some View {
        VStack(spacing: 12) {
            Text("Text Actions")
                .font(.headline)
            
            HStack(spacing: 20) {
                Button(action: {
                    copyToClipboard(selectedText)
                    showingTextActions = false
                }) {
                    VStack {
                        Image(systemName: "doc.on.doc")
                        Text("Copy")
                            .font(.caption)
                    }
                }
                
                Button(action: {
                    shareText(selectedText)
                    showingTextActions = false
                }) {
                    VStack {
                        Image(systemName: "square.and.arrow.up")
                        Text("Share")
                            .font(.caption)
                    }
                }
                
                Button(action: {
                    translateText(selectedText)
                    showingTextActions = false
                }) {
                    VStack {
                        Image(systemName: "globe")
                        Text("Translate")
                            .font(.caption)
                    }
                }
                
                Button(action: {
                    showingTextActions = false
                }) {
                    VStack {
                        Image(systemName: "xmark.circle")
                        Text("Cancel")
                            .font(.caption)
                    }
                    .foregroundColor(.secondary)
                }
            }
        }
        .padding()
        .background(Color.gray.opacity(0.1))
        .cornerRadius(12)
    }
    
    // MARK: - Computed Properties
    
    private var wordCount: Int {
        let combinedText = currentText + " " + partialText
        return combinedText
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .count
    }
    
    // MARK: - Helper Methods
    
    private func copyToClipboard(_ text: String) {
        #if os(iOS)
        UIPasteboard.general.string = text
        
        // Provide haptic feedback
        let impactFeedback = UIImpactFeedbackGenerator(style: .light)
        impactFeedback.impactOccurred()
        #endif
    }
    
    private func shareText(_ text: String) {
        #if os(iOS)
        let activityVC = UIActivityViewController(
            activityItems: [text],
            applicationActivities: nil
        )
        
        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let window = windowScene.windows.first {
            window.rootViewController?.present(activityVC, animated: true)
        }
        #endif
    }
    
    private func translateText(_ text: String) {
        #if os(iOS)
        // This would integrate with translation services
        // For now, we'll just copy to clipboard with a note
        let translationNote = "Translation feature coming soon!\n\nOriginal text:\n\(text)"
        UIPasteboard.general.string = translationNote
        
        // Show a simple alert (in a real app, you'd use proper translation APIs)
        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let window = windowScene.windows.first {
            let alert = UIAlertController(
                title: "Translation",
                message: "Translation feature is coming soon! Original text copied to clipboard.",
                preferredStyle: .alert
            )
            alert.addAction(UIAlertAction(title: "OK", style: .default))
            window.rootViewController?.present(alert, animated: true)
        }
        #endif
    }
}

// MARK: - Enhanced Text Selection

struct SelectableText: View {
    let text: String
    let font: Font
    let color: Color
    @Binding var selectedRange: Range<String.Index>?
    
    var body: some View {
        // This would be a custom implementation for better text selection
        // For now, using the built-in text selection
        if #available(iOS 15.0, *) {
            Text(text)
                .font(font)
                .foregroundColor(color)
                .textSelection(.enabled)
        } else {
            Text(text)
                .font(font)
                .foregroundColor(color)
        }
    }
}

// MARK: - Preview

struct TranscriptionView_Previews: PreviewProvider {
    static var previews: some View {
        Group {
            // Empty state
            TranscriptionView(
                currentText: "",
                partialText: "",
                isRecording: false,
                recognitionState: .idle
            )
            .padding()
            .previewDisplayName("Empty State")
            
            // Recording state
            TranscriptionView(
                currentText: "",
                partialText: "नमस्ते, मैं बोल रहा हूँ",
                isRecording: true,
                recognitionState: .listening
            )
            .padding()
            .previewDisplayName("Recording")
            
            // With content
            TranscriptionView(
                currentText: "Hello, this is a test of the voice recognition system. यह हिंदी और अंग्रेजी का मिश्रण है।",
                partialText: "Processing more text...",
                isRecording: true,
                recognitionState: .processing
            )
            .padding()
            .previewDisplayName("With Content")
        }
    }
}