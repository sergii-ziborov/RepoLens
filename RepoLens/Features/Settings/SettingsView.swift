import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Form {
            Section("Git access") {
                SecureField("Personal access token", text: $model.tokenDraft)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Save token") {
                    model.saveToken()
                }
                Text("Used only to clone private GitHub/GitLab repositories and to raise search rate limits. The token stays in the Keychain on this device.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section("On this device") {
                LabeledContent("Stored graphs", value: "\(model.items.count)")
                LabeledContent("Disk", value: model.storageDescription)
                Text("Source is cloned into Application Support and analyzed on-device. Nothing is uploaded.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section("Product") {
                LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
                LabeledContent("License", value: "Source-available, not MIT")
                Link("Weavatrix", destination: URL(string: "https://weavatrix.com")!)
                Text("RepoLens builds a Weavatrix-shaped evidence graph on iPhone and iPad, and can open graph.json files exported from Weavatrix. Weavatrix itself is a separate MIT-licensed engine and is not bundled here.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section("Legal") {
                Text("RepoLens is proprietary software. The public repository is for review and evaluation. A $3.99 App Store purchase licenses the application, not the source.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .scrollContentBackground(.hidden)
        .background(LensTheme.void)
        .navigationTitle("Settings")
        .preferredColorScheme(.dark)
    }
}
