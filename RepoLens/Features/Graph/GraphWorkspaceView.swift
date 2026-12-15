import SwiftUI

struct GraphWorkspaceView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var query = ""
    @State private var showInsights = false

    var body: some View {
        ZStack(alignment: .top) {
            LensTheme.void.ignoresSafeArea()
            if model.graph == nil {
                EmptyStateView(
                    systemImage: "circle.dashed.inset.filled",
                    title: "No graph open",
                    subtitle: "Open a repository from the library, or add one to build a lens.",
                    actionTitle: "Add repository"
                ) {
                    model.showAddRepo = true
                }
            } else {
                GraphSceneView(controller: model.sceneController)
                    .ignoresSafeArea()

                VStack {
                    GraphToolbar()
                    if model.isLayingOut {
                        HStack(spacing: 8) {
                            ProgressView()
                                .controlSize(.small)
                            Text(model.visualization == .graph ? "Laying out graph…" : "Building towers…")
                                .font(.caption.weight(.medium))
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(.ultraThinMaterial, in: Capsule())
                    }
                    if !query.isEmpty {
                        searchHits
                    }
                    Spacer()
                    if let node = selectedNode {
                        Button {
                            model.selectedNodeID = node.id
                        } label: {
                            HStack(spacing: 10) {
                                Circle()
                                    .fill(LensTheme.kindColor(node.kind))
                                    .frame(width: 10, height: 10)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(node.label)
                                        .font(.subheadline.weight(.semibold))
                                    Text(node.displayPath)
                                        .font(.caption2)
                                        .foregroundStyle(LensTheme.muted)
                                        .lineLimit(1)
                                }
                                Spacer()
                                Text("Inspect")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(LensTheme.accent)
                            }
                            .padding(12)
                            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .padding(.bottom, 8)
                    }
                    if let status = model.status {
                        Text(status)
                            .font(.caption)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(.ultraThinMaterial, in: Capsule())
                            .padding(.bottom, 12)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
            }
        }
        .navigationTitle(model.selectedItem?.name ?? "Weavatrix Map")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, placement: .toolbar, prompt: "Find a file or symbol")
        .toolbar {
            if sizeClass == .regular {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        model.showInspector.toggle()
                    } label: {
                        Image(systemName: "sidebar.trailing")
                    }
                }
                ToolbarItem(placement: .secondaryAction) {
                    Button("Rebuild") {
                        Task { await model.rebuildSelected() }
                    }
                }
                ToolbarItem(placement: .secondaryAction) {
                    NavigationLink {
                        InsightsView()
                    } label: {
                        Label("Insights", systemImage: "point.3.connected.trianglepath.dotted")
                    }
                }
            } else {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            showInsights = true
                        } label: {
                            Label("Insights", systemImage: "point.3.connected.trianglepath.dotted")
                        }
                        Button {
                            Task { await model.rebuildSelected() }
                        } label: {
                            Label("Rebuild graph", systemImage: "arrow.clockwise")
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                    }
                    .accessibilityLabel("Repository actions")
                }
            }
        }
        .sheet(isPresented: Binding(
            get: { sizeClass != .regular && model.selectedNodeID != nil },
            set: { if !$0 { model.selectedNodeID = nil } }
        )) {
            NavigationStack {
                InspectorView()
                    .navigationTitle("Inspector")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Close") { model.selectedNodeID = nil }
                        }
                    }
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showInsights) {
            NavigationStack { InsightsView() }
        }
        .onChange(of: model.colorMode) { _, _ in model.relayout() }
        .onChange(of: model.layer) { _, _ in model.relayout() }
        .onChange(of: model.visualization) { _, _ in model.relayout() }
    }

    private var selectedNode: GraphNode? {
        guard let id = model.selectedNodeID else { return nil }
        return model.graph?.node(id)
    }

    private var searchHits: some View {
        let hits = model.searchNodes(query)
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(hits) { node in
                Button {
                    model.selectNode(node.id)
                    query = ""
                } label: {
                    HStack {
                        Circle()
                            .fill(LensTheme.kindColor(node.kind))
                            .frame(width: 8, height: 8)
                        Text(node.label)
                            .font(.subheadline)
                        Spacer()
                        Text(node.kind.title)
                            .font(.caption2)
                            .foregroundStyle(LensTheme.muted)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                }
                .buttonStyle(.plain)
            }
        }
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
