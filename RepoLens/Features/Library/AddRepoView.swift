import SwiftUI
import UniformTypeIdentifiers

struct AddRepoView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var request = RepoSearchRequest()
    @State private var results: [RemoteRepo] = []
    @State private var totalCount = 0
    @State private var page = 1
    @State private var hasMore = false
    @State private var searching = false
    @State private var loadingMore = false
    @State private var searchError: String?
    @State private var searchGeneration = 0
    @State private var searchTask: Task<Void, Never>?
    @State private var importZip = false
    @State private var importGraph = false
    @FocusState private var searchFocused: Bool

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                LibrarySearchChrome(
                    request: $request,
                    searching: searching && !loadingMore,
                    status: statusText,
                    statusIsError: searchError != nil && !searching,
                    focused: $searchFocused,
                    onSubmit: { scheduleSearch(immediate: true) }
                )
                List {
                    if let direct = directRepo {
                        Button {
                            let input = request.trimmedText
                            Task { await model.addFromURL(input) }
                        } label: {
                            Label(direct.kind == .zip ? "Download archive" : "Clone \(direct.owner)/\(direct.name)",
                                  systemImage: "arrow.down.circle")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(LensTheme.accent)
                        .disabled(model.isWorking)
                        .addRow()
                    }
                    if request.scope == .mine, model.accountLogin == nil {
                        Button("Sign in to search your GitHub") { model.showSignIn = true }
                            .addRow()
                    } else if request.scope == .library {
                        if localMatches.isEmpty {
                            Text("Nothing in your library matches.")
                                .font(.footnote)
                                .foregroundStyle(LensTheme.muted)
                                .addRow(insets: EdgeInsets(top: 8, leading: 20, bottom: 8, trailing: 20))
                        } else {
                            ForEach(localMatches) { item in
                                Button {
                                    model.open(item.id)
                                    dismiss()
                                } label: {
                                    RepoCard(item: item, selected: item.id == model.selectedID)
                                }
                                .buttonStyle(.plain)
                                .addRow()
                            }
                        }
                    } else {
                        ForEach(results) { repo in
                            Button {
                                open(repo)
                            } label: {
                                PublicRepoRow(repo: repo, inLibrary: libraryItem(matching: repo) != nil)
                            }
                            .buttonStyle(.plain)
                            .disabled(model.isWorking)
                            .addRow()
                        }
                        if let searchError, results.isEmpty {
                            Text(searchError)
                                .font(.footnote)
                                .foregroundStyle(LensTheme.coral)
                                .addRow(insets: EdgeInsets(top: 8, leading: 20, bottom: 8, trailing: 20))
                        } else if showEmpty {
                            Text("No repositories for “\(request.trimmedText)”.")
                                .font(.footnote)
                                .foregroundStyle(LensTheme.muted)
                                .addRow(insets: EdgeInsets(top: 8, leading: 20, bottom: 8, trailing: 20))
                        } else if request.trimmedText.count < 2, request.language == nil, request.starFloor == .any {
                            Text("Type a name, owner/repo, or a repository URL.")
                                .font(.footnote)
                                .foregroundStyle(LensTheme.muted)
                                .addRow(insets: EdgeInsets(top: 8, leading: 20, bottom: 8, trailing: 20))
                        }
                        if hasMore {
                            Button {
                                loadMore()
                            } label: {
                                HStack {
                                    if loadingMore { ProgressView().controlSize(.small) }
                                    Text(loadingMore ? "Loading…" : "More results")
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                            .tint(LensTheme.accent)
                            .disabled(loadingMore)
                            .addRow()
                            .onAppear { loadMore() }
                        }
                    }
                    importSection
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .scrollDismissesKeyboard(.interactively)
            }
            .background(LensTheme.void)
            .navigationTitle("Search")
            .navigationBarTitleDisplayMode(.inline)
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
            .onAppear { searchFocused = true }
            .onChange(of: request) { _, _ in scheduleSearch() }
            .onDisappear { searchTask?.cancel() }
        }
        .preferredColorScheme(.dark)
    }

    private var importSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Import a file")
                .font(.caption.weight(.semibold))
                .foregroundStyle(LensTheme.muted)
            Button("Import .zip") { importZip = true }
            Button("Import graph.json") { importGraph = true }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .addRow(insets: EdgeInsets(top: 16, leading: 20, bottom: 12, trailing: 20))
    }

    private var statusText: String? {
        if searching { return nil }
        if let searchError, !results.isEmpty { return searchError }
        guard request.usesGitHub(accountLogin: model.accountLogin), totalCount > 0 else { return nil }
        return "\(totalCount.formatted()) repositories"
    }

    private var showEmpty: Bool {
        !searching && searchError == nil && results.isEmpty && request.usesGitHub(accountLogin: model.accountLogin)
    }

    private var directRepo: ParsedGitURL? {
        guard !request.trimmedText.isEmpty else { return nil }
        return try? GitURLParser.parse(request.trimmedText)
    }

    private var localMatches: [LibraryItem] {
        let query = request.trimmedText.lowercased()
        return model.items
            .sorted { ($0.lastOpenedAt ?? $0.addedAt) > ($1.lastOpenedAt ?? $1.addedAt) }
            .filter { item in
                if let language = request.language,
                   item.languageHint?.caseInsensitiveCompare(language) != .orderedSame {
                    return false
                }
                if query.isEmpty { return true }
                return item.name.lowercased().contains(query)
                    || (item.owner?.lowercased().contains(query) ?? false)
                    || (item.notes?.lowercased().contains(query) ?? false)
            }
    }

    private func libraryItem(matching repo: RemoteRepo) -> LibraryItem? {
        model.items.first {
            $0.name.caseInsensitiveCompare(repo.name) == .orderedSame
                && $0.owner?.caseInsensitiveCompare(repo.owner) == .orderedSame
                && $0.host?.caseInsensitiveCompare(repo.host) == .orderedSame
        }
    }

    private func open(_ repo: RemoteRepo) {
        if let existing = libraryItem(matching: repo) {
            model.open(existing.id)
            dismiss()
        } else {
            Task { await model.addFromURL(repo.webURL) }
        }
    }

    private func scheduleSearch(immediate: Bool = false) {
        searchTask?.cancel()
        searchGeneration += 1
        let generation = searchGeneration
        let snapshot = request
        let login = model.accountLogin
        guard snapshot.scope != .library, snapshot.usesGitHub(accountLogin: login) else {
            results = []
            totalCount = 0
            page = 1
            hasMore = false
            searching = false
            loadingMore = false
            searchError = nil
            return
        }
        searching = true
        loadingMore = false
        searchError = nil
        searchTask = Task {
            if !immediate {
                try? await Task.sleep(nanoseconds: 280_000_000)
            }
            guard !Task.isCancelled, generation == searchGeneration else { return }
            await perform(snapshot, login: login, page: 1, generation: generation, append: false)
        }
    }

    private func loadMore() {
        guard hasMore, !loadingMore, !searching else { return }
        let snapshot = request
        let login = model.accountLogin
        let next = page + 1
        let generation = searchGeneration
        loadingMore = true
        searchTask = Task {
            await perform(snapshot, login: login, page: next, generation: generation, append: true)
        }
    }

    private func perform(
        _ snapshot: RepoSearchRequest,
        login: String?,
        page: Int,
        generation: Int,
        append: Bool
    ) async {
        defer {
            if generation == searchGeneration {
                if append { loadingMore = false } else { searching = false }
            }
        }
        do {
            let found = try await GitHostClient.searchRepositories(
                snapshot,
                accountLogin: login,
                page: page,
                token: KeychainTokenStore.load()
            )
            guard generation == searchGeneration else { return }
            if append {
                var seen = Set(results.map(\.id))
                for repo in found.repos where seen.insert(repo.id).inserted {
                    results.append(repo)
                }
            } else {
                results = found.repos
            }
            totalCount = found.totalCount
            self.page = found.page
            hasMore = found.hasMore
            searchError = nil
        } catch {
            guard generation == searchGeneration else { return }
            if !append { results = [] }
            hasMore = false
            searchError = error.localizedDescription
        }
    }
}

private extension View {
    func addRow(insets: EdgeInsets = EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12)) -> some View {
        listRowInsets(insets)
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }
}
