import SwiftUI

struct GraphToolbar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        HStack(spacing: 10) {
            Picker("View", selection: $model.visualization) {
                ForEach(VisualizationMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 160)

            if model.visualization == .graph {
                Picker("Layer", selection: $model.layer) {
                    ForEach(GraphLayer.allCases) { layer in
                        Text(layer.title).tag(layer)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 140)
            }

            Menu {
                Picker("Color", selection: $model.colorMode) {
                    ForEach(ColorMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
            } label: {
                Label(model.colorMode.title, systemImage: "paintpalette")
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(.ultraThinMaterial, in: Capsule())
            }

            Spacer()

            if model.layout?.truncated == true || model.towerSnapshot?.truncated == true {
                GlowBadge(text: "Top files", tint: LensTheme.gold)
            }
        }
        .padding(8)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
