import SwiftUI
import UniformTypeIdentifiers

struct AddRepoView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var urlText = ""
    @State private var query = ""
    @State private var results: [RemoteRepo] = []
    @State private var searching = false
    @State private var importZip = false
    @State private var importGraph = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    LensCard {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Clone from Git")
                                .font(.headline)
                            Text("Paste a GitHub, GitLab, Bitbucket, or Codeberg URL. Private repos need a token in Settings.")
                                .font(.footnote)
                                .foregroundStyle(LensTheme.muted)
                            TextField("github.com/owner/repo", text: $urlText)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .keyboardType(.URL)
                                .padding(10)
                                .background(LensTheme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            Button {
                                Task { await model.addFromURL(urlText) }
                            } label: {
                                Label("Download and build graph", systemImage: "arrow.down.circle")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(LensTheme.accent)
                            .disabled(urlText.trimmingCharacters(in: .whitespaces).isEmpty || model.isWorking)
                        }
                    }

                    LensCard {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Search GitHub")
                                .font(.headline)
                            SearchField(placeholder: "stars, language, name", text: $query)
                            Button("Search public repositories") {
                                Task { await search() }
                            }
                            .disabled(query.isEmpty || searching)
                            if searching {
                                ProgressView()
                            }
                            ForEach(results) { repo in
                                Button {
                                    urlText = repo.webURL
                                    Task { await model.addFromURL(repo.webURL) }
                                } label: {
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack {
                                            Text("\(repo.owner)/\(repo.name)")
                                                .font(.subheadline.weight(.semibold))
                                            Spacer()
                                            if let stars = repo.stars {
                                                Label("\(stars)", systemImage: "star.fill")
                                                    .font(.caption)
                                                    .foregroundStyle(LensTheme.gold)
                                            }
                                        }
                                        if let description = repo.description {
                                            Text(description)
                                                .font(.caption)
                                                .foregroundStyle(LensTheme.muted)
                                                .lineLimit(2)
                                        }
                                    }
                                    .padding(.vertical, 6)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    LensCard {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Import")
                                .font(.headline)
                            Text("Bring a zip of your own repo, or a graph.json produced by Weavatrix on a Mac.")
                                .font(.footnote)
                                .foregroundStyle(LensTheme.muted)
                            Button("Import .zip") { importZip = true }
                            Button("Import graph.json") { importGraph = true }
                        }
                    }
                }
                .padding(16)
            }
            .background(LensTheme.void)
            .navigationTitle("Add repository")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .fileImporter(isPresented: $importZip, allowedContentTypes: [.zip, .archive]) { result in
                if case .success(let url) = result {
                    Task { await model.importZip(url: url) }
                }
            }
            .fileImporter(isPresented: $importGraph, allowedContentTypes: [.json]) { result in
                if case .success(let url) = result {
                    Task { await model.importGraphJSON(url: url) }
                }
            }
            .overlay {
                if model.isWorking {
                    ZStack {
                        Color.black.opacity(0.35)
                        ProgressView(model.status ?? "Working…")
                            .padding(20)
                            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .ignoresSafeArea()
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func search() async {
        searching = true
        defer { searching = false }
        do {
            results = try await GitHostClient.searchGitHub(query, token: KeychainTokenStore.load())
        } catch {
            model.errorMessage = error.localizedDescription
        }
    }
}
