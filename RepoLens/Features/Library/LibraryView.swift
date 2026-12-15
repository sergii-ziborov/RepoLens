import SwiftUI

struct LibraryView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass
    var onOpen: (() -> Void)?

    init(onOpen: (() -> Void)? = nil) {
        self.onOpen = onOpen
    }

    var body: some View {
        @Bindable var model = model
        List {
            if model.items.isEmpty {
                EmptyStateView(
                    systemImage: "circle.dashed.inset.filled",
                    title: "No repositories yet",
                    subtitle: "Clone a public Git repo, import a zip, or open a Weavatrix graph.json.",
                    actionTitle: "Add repository"
                ) {
                    model.showAddRepo = true
                }
                .listRowBackground(Color.clear)
            } else {
                ForEach(model.filteredItems) { item in
                    Group {
                        if sizeClass == .regular {
                            Button {
                                model.open(item.id)
                            } label: {
                                RepoCard(item: item, selected: item.id == model.selectedID)
                            }
                            .buttonStyle(.plain)
                        } else {
                            Button {
                                model.open(item.id)
                                onOpen?()
                            } label: {
                                RepoCard(item: item, selected: item.id == model.selectedID)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("repository-\(item.id.uuidString)")
                        }
                    }
                    .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .swipeActions {
                        Button(role: .destructive) {
                            model.delete(item)
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(LensTheme.void)
        .navigationTitle("Weavatrix")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $model.search, prompt: "Name, owner, host")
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
                    Image(systemName: "plus")
                }
                .accessibilityLabel("Add repository")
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
                Button("Clone Weavatrix family") {
                    Task { await model.cloneWeavatrixCoreIfNeeded() }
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
    }
}
