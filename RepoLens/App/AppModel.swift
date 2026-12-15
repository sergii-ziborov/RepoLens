import Foundation
import Observation
import SwiftUI

@MainActor
@Observable
final class AppModel {
    var items: [LibraryItem] = []
    var selectedID: UUID?
    var graph: RepoGraph?
    var layout: LayoutSnapshot?
    var selectedNodeID: String?
    var colorMode: ColorMode = .language
    var layer: GraphLayer = .overview
    var visualization: VisualizationMode = .towers
    var towerSnapshot: TowerSnapshot?
    var visibleRelations: Set<RelationKind> = [.imports, .calls]
    var search: String = ""
    var status: String?
    var progress: Double?
    var errorMessage: String?
    var isWorking = false
    var isLayingOut = false
    var showAddRepo = false
    var showSignIn = false
    var showInspector = true
    var accountLogin: String?

    let store = LibraryStore()
    let sceneController = GraphSceneController()
    @ObservationIgnored private var layoutTask: Task<Void, Never>?
    @ObservationIgnored private var layoutGeneration = 0

    var selectedItem: LibraryItem? {
        items.first(where: { $0.id == selectedID })
    }

    var filteredItems: [LibraryItem] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return items.sorted { ($0.lastOpenedAt ?? $0.addedAt) > ($1.lastOpenedAt ?? $1.addedAt) } }
        return items.filter {
            $0.name.lowercased().contains(query)
            || ($0.owner?.lowercased().contains(query) ?? false)
            || ($0.host?.lowercased().contains(query) ?? false)
        }
    }

    func bootstrap() {
        items = store.loadCatalog()
        dropSeededFamily()
        items.removeAll { $0.origin == .sample }
        accountLogin = GitHubAccountStore.load()?.login
        try? store.saveCatalog(items)
        sceneController.onSelect = { [weak self] id in
            Task { @MainActor in
                self?.selectedNodeID = id
            }
        }
        if let firstBuilt = items.first(where: { $0.fileCount > 0 }) {
            open(firstBuilt.id)
        }
        if accountLogin != nil {
            Task { await refreshAccountRepos(reportError: false) }
        }
    }

    func open(_ id: UUID) {
        selectedID = id
        selectedNodeID = nil
        if var item = items.first(where: { $0.id == id }) {
            item.lastOpenedAt = Date()
            upsert(item)
            if item.fileCount == 0, store.loadGraph(for: item.id) == nil, let remote = item.remoteURL {
                Task { await addFromURL(remote) }
                return
            }
        }
        if let graph = store.loadGraph(for: id) {
            apply(graph)
        } else if id == SampleGraph.itemID {
            apply(SampleGraph.make())
        } else {
            graph = nil
            layout = nil
            towerSnapshot = nil
        }
    }

    func apply(_ graph: RepoGraph) {
        self.graph = graph
        relayout()
        status = "\(graph.stats.fileCount) files · \(graph.stats.nodeCount) nodes · \(graph.stats.edgeCount) edges"
    }

    func relayout() {
        guard let graph else {
            isLayingOut = false
            return
        }
        layoutGeneration += 1
        let generation = layoutGeneration
        layoutTask?.cancel()
        let colorMode = colorMode
        let selectedNodeID = selectedNodeID
        isLayingOut = true
        switch visualization {
        case .graph:
            let layer = layer
            layoutTask = Task { [weak self] in
                let snapshot = await Task.detached(priority: .userInitiated) {
                    ForceLayout.layout(
                        graph: graph,
                        layer: layer,
                        colorMode: colorMode,
                        selectedID: selectedNodeID
                    )
                }.value
                guard !Task.isCancelled, let self, generation == self.layoutGeneration else { return }
                self.layout = snapshot
                self.sceneController.applyGraph(snapshot, selectedID: selectedNodeID)
                self.isLayingOut = false
            }
        case .towers:
            layoutTask = Task { [weak self] in
                let snapshot = await Task.detached(priority: .userInitiated) {
                    TowerLayout.layout(graph: graph, colorMode: colorMode)
                }.value
                guard !Task.isCancelled, let self, generation == self.layoutGeneration else { return }
                self.towerSnapshot = snapshot
                self.sceneController.applyTowers(snapshot, selectedID: selectedNodeID)
                self.isLayingOut = false
            }
        }
    }

    func selectNode(_ id: String?) {
        selectedNodeID = id
        sceneController.selectWithoutRebuild(id)
    }

    func dropSeededFamily() {
        let key = "didDropSeededWeavatrixFamily"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        let seeded = items.filter(GitHubLibrary.isSeeded)
        for item in seeded {
            try? store.delete(id: item.id)
        }
        items.removeAll(where: GitHubLibrary.isSeeded)
        if let selectedID, items.contains(where: { $0.id == selectedID }) == false {
            self.selectedID = nil
            graph = nil
            layout = nil
            towerSnapshot = nil
        }
    }

    func signIn(username: String, token: String) async {
        let typedName = username.trimmingCharacters(in: .whitespacesAndNewlines)
        let typedToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typedName.isEmpty || !typedToken.isEmpty else {
            errorMessage = "Enter your GitHub username, or a token."
            return
        }
        isWorking = true
        errorMessage = nil
        status = "Signing in…"
        do {
            let login: String
            let storedToken: String?
            if typedToken.isEmpty {
                login = typedName
                storedToken = nil
            } else {
                login = try await GitHostClient.currentUser(token: typedToken)
                storedToken = typedToken
            }
            let remotes = try await GitHostClient.accountRepositories(login: login, token: storedToken)
            if let storedToken {
                KeychainTokenStore.save(storedToken)
            } else {
                KeychainTokenStore.delete()
            }
            GitHubAccountStore.save(login: login)
            accountLogin = login
            items = GitHubLibrary.merge(local: items, remotes: remotes)
            try? store.saveCatalog(items)
            showSignIn = false
            status = "\(login) · \(remotes.count) repositories"
            isWorking = false
        } catch {
            errorMessage = error.localizedDescription
            status = nil
            isWorking = false
        }
    }

    func signOut() {
        let previous = accountLogin
        GitHubAccountStore.clear()
        KeychainTokenStore.delete()
        accountLogin = nil
        if let previous {
            let stale = items.filter { item in
                item.owner?.caseInsensitiveCompare(previous) == .orderedSame
                    && item.fileCount == 0
                    && store.loadGraph(for: item.id) == nil
            }
            let staleIDs = Set(stale.map(\.id))
            for item in stale {
                try? store.delete(id: item.id)
            }
            items.removeAll { staleIDs.contains($0.id) }
            try? store.saveCatalog(items)
        }
        status = nil
    }

    func refreshAccountRepos(reportError: Bool) async {
        guard let login = accountLogin else { return }
        do {
            if reportError {
                isWorking = true
                errorMessage = nil
            }
            status = "Loading \(login)…"
            let remotes = try await GitHostClient.accountRepositories(login: login, token: KeychainTokenStore.load())
            items = GitHubLibrary.merge(local: items, remotes: remotes)
            try? store.saveCatalog(items)
            status = "\(login) · \(remotes.count) repositories"
        } catch {
            if reportError {
                errorMessage = error.localizedDescription
            }
            status = nil
        }
        if reportError {
            isWorking = false
        }
    }

    var intersections: [CrossRepoHit] {
        let graphs = items.compactMap { item -> (String, RepoGraph)? in
            guard let graph = store.loadGraph(for: item.id) else { return nil }
            return (item.name, graph)
        }
        return CrossRepo.intersections(graphs: graphs)
    }

    func addFromURL(_ raw: String, select: Bool = true) async {
        guard !isWorking else { return }
        isWorking = true
        let id = UUID()
        var saved = false
        defer {
            if !saved { try? store.delete(id: id) }
            isWorking = false
            progress = nil
        }
        do {
            errorMessage = nil
            let parsed = try GitURLParser.parse(raw)
            let existing = items.first {
                parsed.kind == .zip ? $0.remoteURL == parsed.archiveURL?.absoluteString && $0.origin == .zip :
                    $0.host?.caseInsensitiveCompare(parsed.host) == .orderedSame &&
                    $0.owner?.caseInsensitiveCompare(parsed.owner) == .orderedSame &&
                    $0.name.caseInsensitiveCompare(parsed.name) == .orderedSame &&
                    (parsed.branch == nil || $0.defaultBranch == parsed.branch)
            }
            let sourceRoot = store.sourceRoot(for: id)
            progress = 0.1
            status = parsed.kind == .zip ? "Downloading archive…" : "Cloning \(parsed.owner)/\(parsed.name) on this device…"
            let token = KeychainTokenStore.load()
            let result = try await RepoCloner.clone(
                parsed: parsed,
                destination: sourceRoot,
                token: token
            )
            progress = 0.55
            status = "Analyzing on this device…"
            var graph = try await Task.detached(priority: .medium) {
                try GraphBuilder.build(name: parsed.name, root: sourceRoot)
            }.value
            graph.revision = result.revision ?? graph.revision
            try store.saveGraph(graph, for: id)
            let item = LibraryItem(
                id: id,
                name: parsed.name,
                owner: parsed.owner,
                host: parsed.host,
                remoteURL: result.remote.webURL,
                defaultBranch: result.remote.defaultBranch,
                origin: parsed.kind == .zip ? .zip : .git,
                languageHint: result.remote.language,
                addedAt: existing?.addedAt ?? Date(),
                lastOpenedAt: Date(),
                nodeCount: graph.stats.nodeCount,
                edgeCount: graph.stats.edgeCount,
                fileCount: graph.stats.fileCount,
                buildMilliseconds: graph.stats.buildMilliseconds,
                revision: graph.revision,
                notes: result.remote.description ?? existing?.notes
            )
            var updated = items
            if let existing, let index = updated.firstIndex(where: { $0.id == existing.id }) {
                updated[index] = item
            } else {
                updated.insert(item, at: 0)
            }
            try store.saveCatalog(updated)
            items = updated
            saved = true
            if let existing { try? store.delete(id: existing.id) }
            if select || (existing != nil && selectedID == existing?.id) {
                selectedID = id
                apply(graph)
                showAddRepo = false
            }
        } catch {
            errorMessage = error.localizedDescription
            status = nil
        }
    }

    func importZip(url: URL) async {
        do {
            isWorking = true
            errorMessage = nil
            let id = UUID()
            let sourceRoot = store.sourceRoot(for: id)
            status = "Unpacking archive…"
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            try RepoCloner.importZip(from: url, destination: sourceRoot)
            let name = url.deletingPathExtension().lastPathComponent
            status = "Analyzing on this device…"
            let graph = try await Task.detached(priority: .medium) {
                try GraphBuilder.build(name: name, root: sourceRoot)
            }.value
            try store.saveGraph(graph, for: id)
            let item = LibraryItem(
                id: id,
                name: name,
                origin: .zip,
                addedAt: Date(),
                lastOpenedAt: Date(),
                nodeCount: graph.stats.nodeCount,
                edgeCount: graph.stats.edgeCount,
                fileCount: graph.stats.fileCount,
                buildMilliseconds: graph.stats.buildMilliseconds
            )
            upsert(item)
            selectedID = id
            apply(graph)
            showAddRepo = false
        } catch {
            errorMessage = error.localizedDescription
        }
        isWorking = false
        status = nil
    }

    func importGraphJSON(url: URL) async {
        do {
            isWorking = true
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url)
            let graph = try GraphJSONCodec.decode(data)
            let id = UUID()
            try store.saveGraph(graph, for: id)
            let item = LibraryItem(
                id: id,
                name: graph.repositoryName,
                origin: .graphFile,
                addedAt: Date(),
                lastOpenedAt: Date(),
                nodeCount: graph.stats.nodeCount,
                edgeCount: graph.stats.edgeCount,
                fileCount: graph.stats.fileCount,
                buildMilliseconds: 0,
                revision: graph.revision,
                notes: "Imported Weavatrix graph"
            )
            upsert(item)
            selectedID = id
            apply(graph)
            showAddRepo = false
        } catch {
            errorMessage = error.localizedDescription
        }
        isWorking = false
    }

    func rebuildSelected() async {
        guard let item = selectedItem else { return }
        let source = store.sourceRoot(for: item.id)
        guard FileManager.default.fileExists(atPath: source.path) else {
            errorMessage = "This item has no local source. Re-clone it, or import a graph.json."
            return
        }
        do {
            isWorking = true
            status = "Analyzing on this device…"
            let name = item.name
            var graph = try await Task.detached(priority: .medium) {
                try GraphBuilder.build(name: name, root: source)
            }.value
            graph.revision = item.revision ?? graph.revision
            try store.saveGraph(graph, for: item.id)
            var updated = item
            updated.nodeCount = graph.stats.nodeCount
            updated.edgeCount = graph.stats.edgeCount
            updated.fileCount = graph.stats.fileCount
            updated.buildMilliseconds = graph.stats.buildMilliseconds
            upsert(updated)
            apply(graph)
        } catch {
            errorMessage = error.localizedDescription
        }
        isWorking = false
        status = nil
    }

    func delete(_ item: LibraryItem) {
        items.removeAll { $0.id == item.id }
        try? store.delete(id: item.id)
        try? store.saveCatalog(items)
        if selectedID == item.id {
            selectedID = items.first?.id
            if let selectedID {
                open(selectedID)
            } else {
                graph = nil
                layout = nil
            }
        }
    }

    func snippet(for node: GraphNode) -> String? {
        guard let item = selectedItem, let file = node.sourceFile else { return nil }
        return store.readSource(file: file, around: node.sourceLocation, for: item.id)
    }

    func searchNodes(_ query: String) -> [GraphNode] {
        guard let graph, !query.isEmpty else { return [] }
        let needle = query.lowercased()
        return graph.nodes.filter {
            $0.label.lowercased().contains(needle) || $0.id.lowercased().contains(needle)
        }
        .prefix(40)
        .map { $0 }
    }

    var storageDescription: String {
        let bytes = store.storageBytes()
        return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    private func upsert(_ item: LibraryItem) {
        if let index = items.firstIndex(where: { $0.id == item.id }) {
            items[index] = item
        } else {
            items.insert(item, at: 0)
        }
        try? store.saveCatalog(items)
    }
}
