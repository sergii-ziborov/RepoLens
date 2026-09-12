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
    var isCloningFamily = false
    var search: String = ""
    var status: String?
    var progress: Double?
    var errorMessage: String?
    var isWorking = false
    var isLayingOut = false
    var showAddRepo = false
    var showInspector = true
    var tokenDraft: String = KeychainTokenStore.load() ?? ""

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
        seedWeavatrixFamily()
        let sample = SampleGraph.libraryItem()
        if let index = items.firstIndex(where: { $0.origin == .sample }) {
            var refreshed = sample
            refreshed.addedAt = items[index].addedAt
            refreshed.lastOpenedAt = items[index].lastOpenedAt
            items[index] = refreshed
        } else {
            items.insert(sample, at: 0)
        }
        try? store.saveGraph(SampleGraph.make(), for: sample.id)
        try? store.saveCatalog(items)
        sceneController.onSelect = { [weak self] id in
            Task { @MainActor in
                self?.selectedNodeID = id
            }
        }
        if let rust = items.first(where: { $0.name == "weavatrix-rust" && $0.fileCount > 0 }) {
            open(rust.id)
        } else if let firstBuilt = items.first(where: { $0.fileCount > 0 }) {
            open(firstBuilt.id)
        } else if let first = items.first {
            open(first.id)
        }
    }

    func open(_ id: UUID) {
        selectedID = id
        selectedNodeID = nil
        if var item = items.first(where: { $0.id == id }) {
            item.lastOpenedAt = Date()
            upsert(item)
            if item.origin == .catalog && item.fileCount == 0 {
                Task { await addFromURL(item.remoteURL ?? "https://github.com/\(item.owner ?? "Weavatrix")/\(item.name)") }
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

    func seedWeavatrixFamily() {
        for entry in WeavatrixCatalog.entries {
            let card = WeavatrixCatalog.libraryItem(for: entry)
            if !items.contains(where: { $0.name == entry.name && $0.owner == entry.owner }) {
                items.append(card)
            }
        }
    }

    func cloneWeavatrixCoreIfNeeded() async {
        let missing = WeavatrixCatalog.core.filter { entry in
            guard let item = items.first(where: { $0.name == entry.name }) else { return true }
            return item.fileCount == 0 && store.loadGraph(for: item.id) == nil
        }
        guard !missing.isEmpty else { return }
        isCloningFamily = true
        for entry in missing {
            status = "Cloning \(entry.name)…"
            await addFromURL(entry.url, select: entry.name == "weavatrix-rust")
        }
        isCloningFamily = false
        status = "Weavatrix family ready"
    }

    var intersections: [CrossRepoHit] {
        let graphs = items.compactMap { item -> (String, RepoGraph)? in
            guard let graph = store.loadGraph(for: item.id) else { return nil }
            return (item.name, graph)
        }
        return CrossRepo.intersections(graphs: graphs)
    }

    func addFromURL(_ raw: String, select: Bool = true) async {
        do {
            isWorking = true
            errorMessage = nil
            let parsed = try GitURLParser.parse(raw)
            let existing = items.first { $0.name == parsed.name && ($0.owner == parsed.owner || $0.host == parsed.host) }
            let id = existing?.id ?? UUID()
            let sourceRoot = store.sourceRoot(for: id)
            progress = 0.1
            status = "Downloading \(parsed.owner)/\(parsed.name)…"
            let token = KeychainTokenStore.load()
            let result = try await RepoCloner.clone(
                parsed: parsed,
                destination: sourceRoot,
                token: token
            )
            progress = 0.55
            status = "Building graph…"
            let graph = try await Task.detached(priority: .userInitiated) {
                try GraphBuilder.build(name: parsed.name, root: sourceRoot)
            }.value
            try store.saveGraph(graph, for: id)
            let item = LibraryItem(
                id: id,
                name: parsed.name,
                owner: parsed.owner,
                host: parsed.host,
                remoteURL: result.remote.webURL,
                defaultBranch: result.remote.defaultBranch,
                origin: .git,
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
            upsert(item)
            if select {
                selectedID = id
                apply(graph)
                showAddRepo = false
            }
        } catch {
            errorMessage = error.localizedDescription
            status = nil
        }
        isWorking = false
        progress = nil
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
            let graph = try await Task.detached(priority: .userInitiated) {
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
            status = "Rebuilding graph…"
            let name = item.name
            let graph = try await Task.detached(priority: .userInitiated) {
                try GraphBuilder.build(name: name, root: source)
            }.value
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

    func saveToken() {
        let trimmed = tokenDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            KeychainTokenStore.delete()
        } else {
            KeychainTokenStore.save(trimmed)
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
