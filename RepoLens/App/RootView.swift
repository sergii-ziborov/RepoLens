import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        Group {
            if sizeClass == .regular {
                NavigationSplitView {
                    LibraryView()
                        .navigationSplitViewColumnWidth(min: 280, ideal: 320, max: 420)
                } detail: {
                    NavigationStack {
                        GraphWorkspaceView()
                    }
                }
                .inspector(isPresented: Binding(
                    get: { model.showInspector },
                    set: { model.showInspector = $0 }
                )) {
                    InspectorView()
                        .navigationTitle("Inspector")
                }
            } else {
                TabView {
                    NavigationStack {
                        LibraryView()
                    }
                    .tabItem { Label("Library", systemImage: "square.stack.3d.up") }

                    NavigationStack {
                        GraphWorkspaceView()
                    }
                    .tabItem { Label("Map", systemImage: "circle.dashed.inset.filled") }

                    NavigationStack {
                        InsightsView()
                    }
                    .tabItem { Label("Insights", systemImage: "point.3.connected.trianglepath.dotted") }

                    NavigationStack {
                        SettingsView()
                    }
                    .tabItem { Label("Settings", systemImage: "gearshape") }
                }
            }
        }
        .background(LensTheme.void.ignoresSafeArea())
        .sheet(isPresented: Bindable(model).showAddRepo) {
            AddRepoView()
        }
        .alert("Weavatrix", isPresented: Binding(
            get: { model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) { model.errorMessage = nil }
        } message: {
            Text(model.errorMessage ?? "")
        }
    }
}
