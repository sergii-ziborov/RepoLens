import SwiftUI

@main
struct WeavatrixApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .preferredColorScheme(.dark)
                .tint(LensTheme.accent)
                .onAppear { model.bootstrap() }
        }
    }
}
