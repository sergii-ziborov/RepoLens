import SwiftUI

struct GitHubSignInView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var username = ""
    @State private var token = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    LensCard {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Your GitHub")
                                .font(.headline)
                            Text("Sign in to list repositories on your account. Nothing here is a built-in Weavatrix shelf. Analysis still runs on this device.")
                                .font(.footnote)
                                .foregroundStyle(LensTheme.muted)
                            TextField("GitHub username", text: $username)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .padding(10)
                                .background(LensTheme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            SecureField("Personal access token", text: $token)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .padding(10)
                                .background(LensTheme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            Text("A token is how this app signs in. It needs the repo and read:user scopes so private repositories and your login can be read. The token stays in the Keychain.")
                                .font(.footnote)
                                .foregroundStyle(LensTheme.muted)
                            Button("Create a token on GitHub") {
                                if let url = URL(string: "https://github.com/settings/tokens/new?scopes=repo,read:user&description=Weavatrix") {
                                    UIApplication.shared.open(url)
                                }
                            }
                            Button {
                                Task {
                                    await model.signIn(username: username, token: token)
                                    if model.accountLogin != nil { dismiss() }
                                }
                            } label: {
                                Label("Sign in", systemImage: "person.crop.circle.badge.checkmark")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(LensTheme.accent)
                            .disabled(model.isWorking || (username.trimmingCharacters(in: .whitespaces).isEmpty && token.trimmingCharacters(in: .whitespaces).isEmpty))
                        }
                    }
                }
                .padding(16)
            }
            .background(LensTheme.void)
            .navigationTitle("Sign in")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            username = model.accountLogin ?? ""
            token = ""
        }
    }
}
