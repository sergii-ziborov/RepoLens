import SwiftUI

struct GraphToolbar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        @Bindable var model = model
        if sizeClass == .regular {
            regularToolbar(model: $model)
        } else {
            compactToolbar(model: $model)
        }
    }

    private func compactToolbar(model: Bindable<AppModel>) -> some View {
        HStack(spacing: 10) {
            Picker("View", selection: model.visualization) {
                ForEach(VisualizationMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: .infinity)

            if model.wrappedValue.visualization == .graph {
                Menu {
                    Picker("Layer", selection: model.layer) {
                        ForEach(GraphLayer.allCases) { layer in
                            Text(layer.title).tag(layer)
                        }
                    }
                } label: {
                    compactMenuLabel(
                        systemImage: model.wrappedValue.layer == .overview ? "doc.on.doc" : "function",
                        accessibilityLabel: "Layer: \(model.wrappedValue.layer.title)"
                    )
                }
            }

            Menu {
                Picker("Color", selection: model.colorMode) {
                    ForEach(ColorMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
            } label: {
                compactMenuLabel(
                    systemImage: "paintpalette",
                    accessibilityLabel: "Color: \(model.wrappedValue.colorMode.title)"
                )
            }

            if model.wrappedValue.layout?.truncated == true || model.wrappedValue.towerSnapshot?.truncated == true {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(LensTheme.gold)
                    .accessibilityLabel("Showing top files")
            }
        }
        .padding(8)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func regularToolbar(model: Bindable<AppModel>) -> some View {
        HStack(spacing: 10) {
            Picker("View", selection: model.visualization) {
                ForEach(VisualizationMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 160)

            if model.wrappedValue.visualization == .graph {
                Picker("Layer", selection: model.layer) {
                    ForEach(GraphLayer.allCases) { layer in
                        Text(layer.title).tag(layer)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 140)
            }

            Menu {
                Picker("Color", selection: model.colorMode) {
                    ForEach(ColorMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
            } label: {
                Label(model.wrappedValue.colorMode.title, systemImage: "paintpalette")
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(.ultraThinMaterial, in: Capsule())
            }

            Spacer()

            if model.wrappedValue.layout?.truncated == true || model.wrappedValue.towerSnapshot?.truncated == true {
                GlowBadge(text: "Top files", tint: LensTheme.gold)
            }
        }
        .padding(8)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func compactMenuLabel(systemImage: String, accessibilityLabel: String) -> some View {
        Image(systemName: systemImage)
            .font(.body.weight(.semibold))
            .frame(width: 42, height: 34)
            .background(.thinMaterial, in: Capsule())
            .accessibilityLabel(accessibilityLabel)
    }
}
