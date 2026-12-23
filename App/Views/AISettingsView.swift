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

private struct AIProviderSection: View {
    let provider: AIProvider

    @State private var key = ""
    @State private var model = ""
    @State private var models: [String] = []
    @State private var status: String?

    var body: some View {
        Section(provider.title) {
            SecureField("API key", text: $key)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .onChange(of: key) { AIVault.setKey(key, for: provider) }
            if models.isEmpty {
                LabeledContent("Model") {
                    TextField(provider.defaultModel, text: $model)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .multilineTextAlignment(.trailing)
                        .onChange(of: model) { AIVault.setModel(model.isEmpty ? provider.defaultModel : model, for: provider) }
                }
            } else {
                Picker("Model", selection: $model) {
                    ForEach(models, id: \.self) { Text($0).tag($0) }
                }
                .pickerStyle(.navigationLink)
                .onChange(of: model) { AIVault.setModel(model, for: provider) }
            }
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
            var names = try await AIClient(provider: provider, key: key).models()
            // Keep the current choice selectable.
            if !model.isEmpty, !names.contains(model) { names.insert(model, at: 0) }
            models = names
            status = "The key works."
        } catch {
            status = error.localizedDescription
        }
    }
}
