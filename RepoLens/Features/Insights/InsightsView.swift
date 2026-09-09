import SwiftUI

struct InsightsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            if let graph = model.graph {
                VStack(alignment: .leading, spacing: 18) {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        StatChip(title: "Files", value: "\(graph.stats.fileCount)")
                        StatChip(title: "Symbols", value: "\(graph.stats.symbolCount)", tint: LensTheme.magenta)
                        StatChip(title: "Communities", value: "\(graph.communities.count)", tint: LensTheme.violet)
                        StatChip(title: "Endpoints", value: "\(graph.endpoints.count)", tint: LensTheme.coral)
                    }

                    if !model.intersections.isEmpty {
                        section("Weavatrix crossings") {
                            ForEach(model.intersections.prefix(24)) { hit in
                                row(
                                    color: LensTheme.gold,
                                    title: hit.label,
                                    detail: "\(hit.kind) · \(hit.detail)"
                                )
                            }
                        }
                    }

                    section("Languages") {
                        ForEach(graph.stats.languages.sorted(by: { $0.value > $1.value }), id: \.key) { language, count in
                            row(color: LensTheme.languageColor(language), title: language, detail: "\(count) files")
                        }
                    }

                    section("God nodes") {
                        ForEach(graph.godNodes) { node in
                            Button {
                                model.selectNode(node.id)
                            } label: {
                                row(
                                    color: LensTheme.kindColor(node.kind),
                                    title: node.label,
                                    detail: "deg \(node.degree) · in \(node.inDegree) · out \(node.outDegree)"
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    section("Communities") {
                        ForEach(graph.communities.prefix(16)) { community in
                            row(
                                color: LensTheme.communityColor(community.id),
                                title: community.label,
                                detail: "\(community.size) nodes · \(community.languages.joined(separator: ", "))"
                            )
                        }
                    }

                    section("Modules") {
                        ForEach(graph.modules) { module in
                            row(
                                color: LensTheme.violet,
                                title: module.path,
                                detail: "\(module.files) files · \(module.internalEdges) in · \(module.externalEdges) out"
                            )
                        }
                    }

                    if !graph.endpoints.isEmpty {
                        section("Endpoints") {
                            ForEach(graph.endpoints) { endpoint in
                                Button {
                                    model.selectNode(endpoint.id)
                                } label: {
                                    row(
                                        color: LensTheme.coral,
                                        title: "\(endpoint.method) \(endpoint.path)",
                                        detail: endpoint.file
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(16)
            } else {
                EmptyStateView(
                    systemImage: "point.3.connected.trianglepath.dotted",
                    title: "No graph yet",
                    subtitle: "Build or import a repository to see god nodes, communities, modules, and endpoints."
                )
            }
        }
        .background(LensTheme.void)
        .navigationTitle("Insights")
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        LensCard {
            VStack(alignment: .leading, spacing: 10) {
                Text(title)
                    .font(.headline)
                content()
            }
        }
    }

    private func row(color: Color, title: String, detail: String) -> some View {
        HStack(spacing: 10) {
            Circle().fill(color).frame(width: 9, height: 9)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(LensTheme.muted)
                    .lineLimit(1)
            }
            Spacer()
        }
    }
}
