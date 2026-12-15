import SwiftUI

struct LibraryView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass
    var onOpen: (() -> Void)?

    @State private var request = RepoSearchRequest()
    @State private var publicRepos: [RemoteRepo] = []
    @State private var totalCount = 0
    @State private var page = 1
    @State private var hasMore = false
    @State private var searching = false
    @State private var loadingMore = false
    @State private var searchError: String?
    @State private var searchGeneration = 0
    @State private var searchTask: Task<Void, Never>?
    @State private var recents: [String] = []
    @FocusState private var searchFocused: Bool

    init(onOpen: (() -> Void)? = nil) {
        self.onOpen = onOpen
    }

    var body: some View {
        VStack(spacing: 0) {
            LibrarySearchChrome(
                request: $request,
                searching: searching && !loadingMore,
                status: statusText,
                statusIsError: searchError != nil && !searching,
                focused: $searchFocused,
                onSubmit: submitSearch
            )
            List {
                if needsSignInForMine {
                    signInRow
                } else if isLibraryHome {
                    libraryHome
                } else if !request.usesGitHub(accountLogin: model.accountLogin) {
                    filteredLibrary
                } else {
                    githubResults
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .refreshable { await refreshSurface() }
        }
        .background(LensTheme.void)
        .navigationTitle("Weavatrix")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                HStack(spacing: 7) {
                    WeavatrixMark()
                    Text("Weavatrix")
                        .font(.system(.headline, design: .default, weight: .semibold))
                        .foregroundStyle(LensTheme.ink)
                }
                .accessibilityAddTraits(.isHeader)
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    model.showAddRepo = true
                } label: {
                    Image(systemName: "magnifyingglass")
                }
                .accessibilityLabel("Search")
            }
            if sizeClass == .regular {
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink {
                        SettingsView()
                    } label: {
                        Image(systemName: "gearshape")
                    }
                }
            }
            ToolbarItem(placement: .secondaryAction) {
                if model.accountLogin == nil {
                    Button("Sign in") { model.showSignIn = true }
                } else {
                    Button("Refresh GitHub") {
                        Task { await model.refreshAccountRepos(reportError: true) }
                    }
                }
            }
        }
        .overlay {
            if model.isWorking {
                ProgressView(model.status ?? "Working…")
                    .padding(18)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
        .onAppear { recents = RecentRepoSearches.load() }
        .onChange(of: request) { _, _ in
            scheduleSearch()
        }
        .onDisappear { searchTask?.cancel() }
    }

    @ViewBuilder
    private var libraryHome: some View {
        accountHeader
        if !recents.isEmpty {
            sectionTitle("Recent searches")
            recentRow
        }
        if let featured = zipTarget {
            sectionTitle("This repository")
            publicButton(featured, enteredURL: request.trimmedText)
        }
        if model.items.isEmpty {
            Text("All searches public GitHub. Library filters what you already added. Mine lists the signed-in account.")
                .font(.footnote)
                .foregroundStyle(LensTheme.muted)
                .libraryRow(insets: EdgeInsets(top: 4, leading: 20, bottom: 8, trailing: 20))
        }
        ForEach(sortedLibrary) { item in
            repositoryRow(item)
        }
    }

    @ViewBuilder
    private var filteredLibrary: some View {
        if libraryMatches.isEmpty {
            Text("Nothing in your library matches.")
                .font(.footnote)
                .foregroundStyle(LensTheme.muted)
                .libraryRow(insets: EdgeInsets(top: 8, leading: 20, bottom: 8, trailing: 20))
        } else {
            ForEach(libraryMatches) { item in
                repositoryRow(item)
            }
        }
    }

    @ViewBuilder
    private var githubResults: some View {
        if !libraryMatches.isEmpty, request.trimmedText.isEmpty == false || request.language != nil {
            sectionTitle("In your library")
            ForEach(libraryMatches) { item in
                repositoryRow(item)
            }
        }
        if let featured = featuredRemote {
            sectionTitle("This repository")
            publicButton(featured, enteredURL: request.trimmedText)
        }
        ForEach(visiblePublic) { repo in
            publicButton(repo)
        }
        if let searchError, publicRepos.isEmpty, featuredRemote == nil {
            VStack(alignment: .leading, spacing: 8) {
                Text(searchError)
                    .font(.footnote)
                    .foregroundStyle(LensTheme.coral)
                Button("Try again") { scheduleSearch(immediate: true) }
                    .buttonStyle(.bordered)
                    .tint(LensTheme.accent)
            }
            .libraryRow(insets: EdgeInsets(top: 8, leading: 20, bottom: 8, trailing: 20))
        } else if showNoResults {
            Text("No repositories match.")
                .font(.footnote)
                .foregroundStyle(LensTheme.muted)
                .libraryRow(insets: EdgeInsets(top: 8, leading: 20, bottom: 8, trailing: 20))
        }
        if hasMore {
            Button {
                loadMore()
            } label: {
                HStack(spacing: 8) {
                    if loadingMore { ProgressView().controlSize(.small) }
                    Text(loadingMore ? "Loading…" : "More results")
                        .font(.subheadline.weight(.semibold))
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .tint(LensTheme.accent)
            .disabled(loadingMore)
            .libraryRow()
            .onAppear { loadMore() }
        }
    }

    private var recentRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(recents, id: \.self) { recent in
                        Button(recent) {
                            request.text = recent
                            searchFocused = false
                        }
                        .font(.caption.weight(.semibold))
                        .buttonStyle(.bordered)
                        .tint(LensTheme.accent)
                    }
                }
            }
            Button("Clear recent") {
                RecentRepoSearches.clear()
                recents = []
            }
            .font(.caption)
            .foregroundStyle(LensTheme.muted)
        }
        .libraryRow(insets: EdgeInsets(top: 4, leading: 20, bottom: 4, trailing: 20))
    }

    @ViewBuilder
    private var accountHeader: some View {
        if model.accountLogin == nil {
            signInRow
        } else if let login = model.accountLogin {
            VStack(alignment: .leading, spacing: 2) {
                Text("GitHub · \(login)")
                    .font(.subheadline.weight(.semibold))
                Text("Not opened yet: newest on GitHub first. After you open one, that card moves to the top.")
                    .font(.caption)
                    .foregroundStyle(LensTheme.muted)
            }
            .libraryRow(insets: EdgeInsets(top: 8, leading: 20, bottom: 0, trailing: 20))
        }
    }

    private var signInRow: some View {
        Button {
            model.showSignIn = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "person.crop.circle")
                    .font(.title2)
                    .foregroundStyle(LensTheme.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Sign in to GitHub")
                        .font(.headline)
                        .foregroundStyle(LensTheme.ink)
                    Text("Your repositories, including private ones.")
                        .font(.caption)
                        .foregroundStyle(LensTheme.muted)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(LensTheme.muted)
            }
            .padding(14)
            .background(LensTheme.elevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(LensTheme.stroke.opacity(0.7), lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
        .libraryRow()
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(LensTheme.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .libraryRow(insets: EdgeInsets(top: 12, leading: 20, bottom: 0, trailing: 20))
    }

    private func repositoryRow(_ item: LibraryItem) -> some View {
        Button {
            model.open(item.id)
            if sizeClass != .regular { onOpen?() }
        } label: {
            RepoCard(item: item, selected: item.id == model.selectedID)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("repository-\(item.id.uuidString)")
        .libraryRow()
        .swipeActions {
            Button(role: .destructive) {
                model.delete(item)
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }

    private func publicButton(_ repo: RemoteRepo, enteredURL: String? = nil) -> some View {
        let selectedBranch = enteredURL.flatMap { (try? GitURLParser.parse($0))?.branch }
        let match = libraryItem(matching: repo)
        let existing = selectedBranch == nil || match?.defaultBranch == selectedBranch ? match : nil
        return Button {
            rememberCurrentSearch()
            if let existing {
                model.open(existing.id)
                request.text = ""
                if sizeClass != .regular { onOpen?() }
            } else {
                Task { await openRemote(enteredURL ?? repo.webURL) }
            }
        } label: {
            PublicRepoRow(repo: repo, inLibrary: existing != nil)
        }
        .buttonStyle(.plain)
        .disabled(model.isWorking)
        .libraryRow()
    }

    private var needsSignInForMine: Bool {
        request.scope == .mine && model.accountLogin == nil
    }

    private var isLibraryHome: Bool {
        !needsSignInForMine
            && request.trimmedText.isEmpty
            && request.language == nil
            && request.starFloor == .any
            && !request.usesGitHub(accountLogin: model.accountLogin)
    }

    private var statusText: String? {
        if searching { return nil }
        if let searchError, !publicRepos.isEmpty { return searchError }
        guard request.usesGitHub(accountLogin: model.accountLogin), totalCount > 0 else { return nil }
        return "\(totalCount.formatted()) repositories"
    }

    private var showNoResults: Bool {
        !searching
            && searchError == nil
            && publicRepos.isEmpty
            && featuredRemote == nil
            && libraryMatches.isEmpty
    }

    private var sortedLibrary: [LibraryItem] {
        model.items.sorted { ($0.lastOpenedAt ?? $0.addedAt) > ($1.lastOpenedAt ?? $1.addedAt) }
    }

    private var directRepo: ParsedGitURL? {
        guard !request.trimmedText.isEmpty else { return nil }
        return try? GitURLParser.parse(request.trimmedText)
    }

    private var zipTarget: RemoteRepo? {
        guard let direct = directRepo, direct.kind == .zip else { return nil }
        return placeholder(for: direct)
    }

    private var libraryMatches: [LibraryItem] {
        sortedLibrary.filter { item in
            if let language = request.language,
               item.languageHint?.caseInsensitiveCompare(language) != .orderedSame {
                return false
            }
            let query = request.trimmedText.lowercased()
            if query.isEmpty { return true }
            if let direct = directRepo, direct.kind != .zip {
                return item.name.caseInsensitiveCompare(direct.name) == .orderedSame
                    && item.owner?.caseInsensitiveCompare(direct.owner) == .orderedSame
            }
            return item.name.lowercased().contains(query)
                || (item.owner?.lowercased().contains(query) ?? false)
                || (item.host?.lowercased().contains(query) ?? false)
                || (item.notes?.lowercased().contains(query) ?? false)
                || (item.languageHint?.lowercased().contains(query) ?? false)
        }
    }

    private var featuredRemote: RemoteRepo? {
        guard let direct = directRepo, direct.kind != .zip else { return nil }
        if libraryMatches.contains(where: { matches($0, owner: direct.owner, name: direct.name) }) {
            return nil
        }
        if let found = publicRepos.first(where: { matches($0, owner: direct.owner, name: direct.name) }) {
            return found
        }
        return placeholder(for: direct)
    }

    private var visiblePublic: [RemoteRepo] {
        publicRepos.filter { repo in
            if let featured = featuredRemote, matches(repo, owner: featured.owner, name: featured.name) {
                return false
            }
            if libraryMatches.contains(where: { matches($0, owner: repo.owner, name: repo.name) }) {
                return false
            }
            return true
        }
    }

    private func placeholder(for parsed: ParsedGitURL) -> RemoteRepo {
        RemoteRepo(
            host: parsed.host,
            owner: parsed.owner,
            name: parsed.name,
            description: nil,
            language: nil,
            stars: nil,
            forks: nil,
            defaultBranch: parsed.branch ?? "main",
            cloneURL: parsed.webURL + ".git",
            webURL: parsed.archiveURL?.absoluteString ?? parsed.webURL,
            isPrivate: false
        )
    }

    private func libraryItem(matching repo: RemoteRepo) -> LibraryItem? {
        model.items.first {
            $0.host?.caseInsensitiveCompare(repo.host) == .orderedSame &&
                matches($0, owner: repo.owner, name: repo.name)
        }
    }

    private func matches(_ item: LibraryItem, owner: String, name: String) -> Bool {
        item.name.caseInsensitiveCompare(name) == .orderedSame
            && item.owner?.caseInsensitiveCompare(owner) == .orderedSame
    }

    private func matches(_ repo: RemoteRepo, owner: String, name: String) -> Bool {
        repo.name.caseInsensitiveCompare(name) == .orderedSame
            && repo.owner.caseInsensitiveCompare(owner) == .orderedSame
    }

    private func submitSearch() {
        rememberCurrentSearch()
        scheduleSearch(immediate: true)
    }

    private func rememberCurrentSearch() {
        RecentRepoSearches.remember(request.text)
        recents = RecentRepoSearches.load()
    }

    private func refreshSurface() async {
        if request.usesGitHub(accountLogin: model.accountLogin) {
            scheduleSearch(immediate: true)
        } else if model.accountLogin != nil {
            await model.refreshAccountRepos(reportError: true)
        }
    }

    private func scheduleSearch(immediate: Bool = false) {
        searchTask?.cancel()
        searchGeneration += 1
        let generation = searchGeneration
        let snapshot = request
        let login = model.accountLogin
        guard snapshot.usesGitHub(accountLogin: login) else {
            publicRepos = []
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
            await performSearch(snapshot, login: login, page: 1, generation: generation, append: false)
        }
    }

    private func loadMore() {
        guard hasMore, !loadingMore, !searching else { return }
        let snapshot = request
        let login = model.accountLogin
        guard snapshot.githubQuery(accountLogin: login) != nil else { return }
        let next = page + 1
        let generation = searchGeneration
        loadingMore = true
        searchTask = Task {
            await performSearch(snapshot, login: login, page: next, generation: generation, append: true)
        }
    }

    private func performSearch(
        _ snapshot: RepoSearchRequest,
        login: String?,
        page: Int,
        generation: Int,
        append: Bool
    ) async {
        defer {
            if generation == searchGeneration {
                if append {
                    loadingMore = false
                } else {
                    searching = false
                }
            }
        }
        do {
            let found = try await GitHostClient.searchRepositories(snapshot, accountLogin: login, page: page, token: KeychainTokenStore.load())
            guard generation == searchGeneration else { return }
            if append {
                var seen = Set(publicRepos.map(\.id))
                for repo in found.repos where seen.insert(repo.id).inserted {
                    publicRepos.append(repo)
                }
            } else {
                publicRepos = found.repos
            }
            totalCount = found.totalCount
            self.page = found.page
            hasMore = found.hasMore
            searchError = nil
        } catch {
            guard generation == searchGeneration else { return }
            if !append { publicRepos = [] }
            hasMore = false
            searchError = error.localizedDescription
        }
    }

    private func openRemote(_ webURL: String) async {
        await model.addFromURL(webURL)
        guard model.errorMessage == nil else { return }
        request.text = ""
        publicRepos = []
        totalCount = 0
        hasMore = false
        searchError = nil
        if sizeClass != .regular { onOpen?() }
    }
}

private extension View {
    func libraryRow(insets: EdgeInsets = EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12)) -> some View {
        listRowInsets(insets)
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }
}
