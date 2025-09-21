//
//  LanguageSelectionView.swift
//  HinglishWispr
//
//  Created on 19/09/2025
//  Real-time voice dictation for Hindi, Hinglish, and Punjabi speech
//

import SwiftUI
#if os(iOS)
import UIKit
#endif

struct LanguageSelectionView: View {
    @Binding var selectedLanguage: SupportedLanguage
    let onLanguageSelected: (SupportedLanguage) -> Void
    @Environment(\.presentationMode) var presentationMode
    
    @State private var searchText = ""
    @State private var showingLanguageInfo = false
    @State private var selectedLanguageInfo: SupportedLanguage?
    
    private var filteredLanguages: [SupportedLanguage] {
        if searchText.isEmpty {
            return SupportedLanguage.sortedByPopularity
        } else {
            return SupportedLanguage.allCases.filter { language in
                language.displayName.localizedCaseInsensitiveContains(searchText) ||
                language.shortName.localizedCaseInsensitiveContains(searchText) ||
                language.rawValue.localizedCaseInsensitiveContains(searchText)
            }
        }
    }
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Search bar
                searchBar
                
                // Language list
                languageList
                
                // Current selection footer
                selectionFooter
            }
            .navigationTitle("Select Language")
            .navigationBarTitleDisplayMode(.large)
            .navigationBarItems(
                leading: Button("Cancel") {
                    presentationMode.wrappedValue.dismiss()
                },
                trailing: Button("Done") {
                    presentationMode.wrappedValue.dismiss()
                }
                .fontWeight(.semibold)
            )
        }
        .sheet(isPresented: $showingLanguageInfo) {
            if let language = selectedLanguageInfo {
                LanguageInfoView(language: language)
            }
        }
    }
    
    // MARK: - Search Bar
    private var searchBar: some View {
        HStack {
            Image(systemName: "magnifyingglass")
                .foregroundColor(.secondary)
            
            TextField("Search languages...", text: $searchText)
                .textFieldStyle(PlainTextFieldStyle())
            
            if !searchText.isEmpty {
                Button(action: {
                    searchText = ""
                }) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(10)
        .padding(.horizontal)
        .padding(.top, 8)
    }
    
    // MARK: - Language List
    private var languageList: some View {
        List {
            // Popular languages section
            if searchText.isEmpty {
                Section {
                    ForEach(Array(filteredLanguages.prefix(3)), id: \.id) { language in
                        languageRow(for: language, isPopular: true)
                    }
                } header: {
                    Text("Popular")
                }
                
                Section {
                    ForEach(Array(filteredLanguages.dropFirst(3)), id: \.id) { language in
                        languageRow(for: language, isPopular: false)
                    }
                } header: {
                    Text("All Languages")
                }
            } else {
                // Search results
                Section {
                    ForEach(filteredLanguages, id: \.id) { language in
                        languageRow(for: language, isPopular: false)
                    }
                } header: {
                    Text("Search Results")
                }
            }
        }
        .listStyle(InsetGroupedListStyle())
    }
    
    // MARK: - Language Row
    private func languageRow(for language: SupportedLanguage, isPopular: Bool) -> some View {
        Button(action: {
            selectedLanguage = language
            onLanguageSelected(language)
            impactFeedback(.light)
        }) {
            HStack(spacing: 15) {
                // Flag emoji
                Text(language.flagEmoji)
                    .font(.title2)
                
                // Language info
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(language.displayName)
                            .font(.headline)
                            .foregroundColor(.primary)
                        
                        if isPopular {
                            Image(systemName: "star.fill")
                                .font(.caption)
                                .foregroundColor(.orange)
                        }
                        
                        if language.isCodeSwitching {
                            Text("Mixed")
                                .font(.caption)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.blue.opacity(0.1))
                                .foregroundColor(.blue)
                                .cornerRadius(4)
                        }
                    }
                    
                    HStack {
                        Text(language.scriptType.displayName)
                            .font(.caption)
                            .foregroundColor(.secondary)
                        
                        Text("•")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        
                        Text(language.preferredProvider.displayName)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                
                Spacer()
                
                // Info button
                Button(action: {
                    selectedLanguageInfo = language
                    showingLanguageInfo = true
                }) {
                    Image(systemName: "info.circle")
                        .foregroundColor(.blue)
                }
                .buttonStyle(PlainButtonStyle())
                
                // Selection checkmark
                if language == selectedLanguage {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.blue)
                        .font(.title3)
                }
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(PlainButtonStyle())
    }
    
    // MARK: - Selection Footer
    private var selectionFooter: some View {
        VStack(spacing: 12) {
            Divider()
            
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Current Selection")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    
                    HStack {
                        Text(selectedLanguage.flagEmoji)
                        Text(selectedLanguage.displayName)
                            .font(.headline)
                    }
                    .foregroundColor(.primary)
                }
                
                Spacer()
                
                Button("Select") {
                    onLanguageSelected(selectedLanguage)
                    presentationMode.wrappedValue.dismiss()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
            .padding(.horizontal)
            .padding(.bottom, 8)
        }
        .background(Color(.systemBackground))
    }
    
    // MARK: - Helper Methods
    enum FeedbackStyle {
        case light, medium, heavy
    }
    
    private func impactFeedback(_ style: FeedbackStyle) {
        #if os(iOS)
        let uiStyle: UIImpactFeedbackGenerator.FeedbackStyle
        switch style {
        case .light:
            uiStyle = .light
        case .medium:
            uiStyle = .medium
        case .heavy:
            uiStyle = .heavy
        }
        let impactFeedback = UIImpactFeedbackGenerator(style: uiStyle)
        impactFeedback.impactOccurred()
        #endif
    }
}

// MARK: - Language Info View

struct LanguageInfoView: View {
    let language: SupportedLanguage
    @Environment(\.presentationMode) var presentationMode
    
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // Header
                    languageHeader
                    
                    // Basic info
                    infoSection
                    
                    // Provider info
                    providerSection
                    
                    // Script info
                    scriptSection
                    
                    // Features
                    featuresSection
                    
                    Spacer()
                }
                .padding()
            }
            .navigationTitle("Language Info")
            .navigationBarTitleDisplayMode(.large)
            .navigationBarItems(trailing: Button("Done") {
                presentationMode.wrappedValue.dismiss()
            })
        }
    }
    
    private var languageHeader: some View {
        HStack {
            Text(language.flagEmoji)
                .font(.system(size: 48))
            
            VStack(alignment: .leading) {
                Text(language.displayName)
                    .font(.title2)
                    .fontWeight(.bold)
                
                Text("ISO Code: \(language.isoCode)")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            
            Spacer()
        }
    }
    
    private var infoSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Basic Information")
                .font(.headline)
            
            InfoRow(title: "Script", value: language.scriptType.displayName)
            InfoRow(title: "Short Name", value: language.shortName)
            InfoRow(title: "Language Code", value: language.rawValue)
            
            if language.isCodeSwitching {
                InfoRow(title: "Type", value: "Code-switching language (Mixed)")
            }
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(12)
    }
    
    private var providerSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Speech Recognition")
                .font(.headline)
            
            InfoRow(title: "Primary Provider", value: language.preferredProvider.displayName)
            
            if let fallback = language.fallbackProvider {
                InfoRow(title: "Fallback Provider", value: fallback.displayName)
            }
            
            InfoRow(title: "Google Code", value: language.googleLanguageCode)
            InfoRow(title: "Reverie Code", value: language.reverieLanguageCode)
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(12)
    }
    
    private var scriptSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Script & Romanization")
                .font(.headline)
            
            InfoRow(title: "Script Type", value: language.scriptType.displayName)
            InfoRow(title: "Supports Romanization", value: language.supportsRomanization ? "Yes" : "No")
            InfoRow(title: "Apple Locale", value: language.appleLocaleIdentifier)
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(12)
    }
    
    private var featuresSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Features")
                .font(.headline)
            
            FeatureRow(title: "Romanization Support", isEnabled: language.supportsRomanization)
            FeatureRow(title: "Code Switching", isEnabled: language.isCodeSwitching)
            
            Text("This language is best recognized using \(language.preferredProvider.displayName) for optimal accuracy.")
                .font(.caption)
                .foregroundColor(.secondary)
                .padding(.top, 8)
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(12)
    }
}

// MARK: - Helper Views

struct InfoRow: View {
    let title: String
    let value: String
    
    var body: some View {
        HStack {
            Text(title)
                .foregroundColor(.secondary)
            
            Spacer()
            
            Text(value)
                .fontWeight(.medium)
        }
    }
}

struct FeatureRow: View {
    let title: String
    let isEnabled: Bool
    
    var body: some View {
        HStack {
            Text(title)
                .foregroundColor(.secondary)
            
            Spacer()
            
            Image(systemName: isEnabled ? "checkmark.circle.fill" : "xmark.circle.fill")
                .foregroundColor(isEnabled ? .green : .red)
        }
    }
}

// MARK: - Preview

struct LanguageSelectionView_Previews: PreviewProvider {
    static var previews: some View {
        LanguageSelectionView(
            selectedLanguage: .constant(.hinglish),
            onLanguageSelected: { _ in }
        )
        
        LanguageInfoView(language: .hinglish)
            .previewDisplayName("Language Info")
    }
}