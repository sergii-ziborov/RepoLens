import SwiftUI

struct RootView: View {
    private enum AppTab: Hashable {
        case library
        case map
        case insights
        case settings
    }

    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var selectedTab: AppTab = .library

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
                TabView(selection: $selectedTab) {
                    NavigationStack {
                        LibraryView {
                            selectedTab = .map
                        }
                    }
                    .tabItem { Label("Library", systemImage: "square.stack.3d.up") }
                    .tag(AppTab.library)

                    NavigationStack {
                        GraphWorkspaceView()
                    }
                    .tabItem { Label("Map", systemImage: "map") }
                    .tag(AppTab.map)

                    NavigationStack {
                        InsightsView()
                    }
                    .tabItem { Label("Insights", systemImage: "point.3.connected.trianglepath.dotted") }
                    .tag(AppTab.insights)

                    NavigationStack {
                        SettingsView()
                    }
                    .tabItem { Label("Settings", systemImage: "gearshape") }
                    .tag(AppTab.settings)
                }
            }
        }
        .background(LensTheme.void.ignoresSafeArea())
        .sheet(isPresented: Bindable(model).showAddRepo) {
            AddRepoView()
        }
        .sheet(isPresented: Bindable(model).showSignIn) {
            GitHubSignInView()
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
