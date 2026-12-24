import SwiftUI
import CidrioKit

/// API keys and models for the AI DJ.
struct AISettingsView: View {
    var showsDone = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            ForEach(AIProvider.allCases) { AIProviderSection(provider: $0) }
            Section {
            } footer: {
                Text("Keys are kept in this iPhone's Keychain and sent only to their own service. API use is billed by that service, separately from a Claude, ChatGPT or Gemini subscription.")
            }
        }
        .navigationTitle("AI DJ Keys")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if showsDone {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

/// A dropdown of models: the suggested ones with a note on each, then
/// whatever else the key can use.
struct ModelMenu: View {
    let provider: AIProvider
    @Binding var selection: String

    var body: some View {
        let suggested = AIVault.suggestedModels(for: provider)
        let known = Set(suggested.map(\.id))
        let others = AIVault.loadedModels(for: provider).filter { !known.contains($0) }
        Picker("Model", selection: $selection) {
            Section("Suggested") {
                ForEach(suggested, id: \.id) { Text($0.name).tag($0.id) }
            }
            if !others.isEmpty {
                Section("All Models") {
                    ForEach(others, id: \.self) { Text($0).tag($0) }
                }
            }
            // A saved choice from before stays selectable.
            if !selection.isEmpty, !known.contains(selection), !others.contains(selection) {
                Text(selection).tag(selection)
            }
        }
        .pickerStyle(.menu)
        .onChange(of: selection) {
            if !selection.isEmpty { AIVault.setModel(selection, for: provider) }
        }
    }
}

private struct AIProviderSection: View {
    let provider: AIProvider

    @State private var key = ""
    @State private var model = ""
    @State private var status: String?

    var body: some View {
        Section(provider.title) {
            SecureField("API key", text: $key)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .onChange(of: key) { AIVault.setKey(key, for: provider) }
            ModelMenu(provider: provider, selection: $model)
            Button("Test Key and Load Models") { Task { await load() } }
                .disabled(key.isEmpty)
            if let status {
                Text(status).font(.footnote).foregroundStyle(.secondary)
            }
            Link("Get a \(provider.title) key", destination: provider.keyPage)
        }
        .onAppear {
            key = AIVault.key(for: provider)
            model = AIVault.model(for: provider)
        }
    }

    private func load() async {
        status = "Checking…"
        do {
            let names = try await AIClient(provider: provider, key: key).models()
            AIVault.setLoadedModels(names, for: provider)
            status = "The key works. \(names.count) models are in the list."
        } catch {
            status = error.localizedDescription
        }
    }
}
