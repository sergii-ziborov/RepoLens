import SwiftUI

struct InspectorView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let graph = model.graph, let item = model.selectedItem {
                    summary(graph, item: item)
                }
                if let node = selectedNode {
                    nodeCard(node)
                    neighbors(of: node)
                    if let snippet = model.snippet(for: node) {
                        LensCard {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Source")
                                    .font(.headline)
                                Text(snippet)
                                    .font(.system(.caption, design: .monospaced))
                                    .textSelection(.enabled)
                            }
                        }
                    }
                } else {
                    Text("Tap a node in the lens to inspect it.")
                        .font(.subheadline)
                        .foregroundStyle(LensTheme.muted)
                }
            }
            .padding(16)
        }
        .background(LensTheme.void)
    }

    private var selectedNode: GraphNode? {
        guard let id = model.selectedNodeID else { return nil }
        return model.graph?.node(id)
    }

    private func summary(_ graph: RepoGraph, item: LibraryItem) -> some View {
        LensCard {
            VStack(alignment: .leading, spacing: 10) {
                Text(item.name)
                    .font(.title3.weight(.semibold))
                Text(item.subtitle)
                    .font(.caption)
                    .foregroundStyle(LensTheme.muted)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    StatChip(title: "Files", value: "\(graph.stats.fileCount)")
                    StatChip(title: "Nodes", value: "\(graph.stats.nodeCount)", tint: LensTheme.magenta)
                    StatChip(title: "Edges", value: "\(graph.stats.edgeCount)", tint: LensTheme.gold)
                    StatChip(title: "Build", value: String(format: "%.0f ms", graph.stats.buildMilliseconds), tint: LensTheme.mint)
                }
            }
        }
    }

    private func nodeCard(_ node: GraphNode) -> some View {
        LensCard {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    GlowBadge(text: node.kind.title, tint: LensTheme.kindColor(node.kind))
                    if let language = node.language {
                        GlowBadge(text: language, tint: LensTheme.languageColor(language))
                    }
                    Spacer()
                }
                Text(node.label)
                    .font(.title3.weight(.semibold))
                Text(node.id)
                    .font(.caption.monospaced())
                    .foregroundStyle(LensTheme.muted)
                    .textSelection(.enabled)
                HStack {
                    metric("in", node.inDegree)
                    metric("out", node.outDegree)
                    metric("community", node.community)
                }
                if let file = node.sourceFile {
                    Text(file)
                        .font(.caption)
                        .foregroundStyle(LensTheme.accent)
                }
            }
        }
    }

    private func neighbors(of node: GraphNode) -> some View {
        let edges = (model.graph?.outgoing(from: node.id) ?? []) + (model.graph?.incoming(to: node.id) ?? [])
        return LensCard {
            VStack(alignment: .leading, spacing: 8) {
                Text("Neighborhood")
                    .font(.headline)
                if edges.isEmpty {
                    Text("No typed edges in this projection.")
                        .font(.caption)
                        .foregroundStyle(LensTheme.muted)
                } else {
                    ForEach(edges.prefix(24)) { edge in
                        let otherID = edge.source == node.id ? edge.target : edge.source
                        Button {
                            model.selectNode(otherID)
                        } label: {
                            HStack {
                                Text(edge.relation.title)
                                    .font(.caption2)
                                    .foregroundStyle(LensTheme.accent)
                                    .frame(width: 72, alignment: .leading)
                                Text(model.graph?.node(otherID)?.label ?? otherID)
                                    .font(.subheadline)
                                    .lineLimit(1)
                                Spacer()
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func metric(_ title: String, _ value: Int) -> some View {
        VStack(alignment: .leading) {
            Text(title.uppercased())
                .font(.caption2)
                .foregroundStyle(LensTheme.muted)
            Text("\(value)")
                .font(.headline.monospacedDigit())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
