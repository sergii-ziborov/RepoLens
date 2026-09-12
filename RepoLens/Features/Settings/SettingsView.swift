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
                Link("Weavatrix Online", destination: URL(string: "https://app.weavatrix.com")!)
                Text("Weavatrix for iPhone and iPad is the private, on-device map in the Weavatrix product family. It can open graph.json files exported by Weavatrix Online and the desktop engine.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section("Legal") {
                Text("Weavatrix for iPhone and iPad is proprietary software. The public source repository is available for review and evaluation; an application license does not license the source.")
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
