import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Form {
            Section("GitHub") {
                if let login = model.accountLogin {
                    LabeledContent("Signed in", value: login)
                    Button("Refresh repositories") {
                        Task { await model.refreshAccountRepos(reportError: true) }
                    }
                    Button("Sign out", role: .destructive) {
                        model.signOut()
                    }
                } else {
                    Button("Sign in to GitHub") {
                        model.showSignIn = true
                    }
                }
                Text("Sign in lists repositories on your account. The + button adds any other public or private repository. The token stays in the Keychain and is sent only to GitHub.")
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
                LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.1")
                LabeledContent("Engine", value: WeavatrixDevice.version())
                LabeledContent("License", value: "Source-available, not MIT")
                Text("Graphs are built by the Weavatrix engine linked into this app. Cloning a GitHub, GitLab, Bitbucket, or Codeberg repository only downloads the files. Analysis stays on this iPhone or iPad.")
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
