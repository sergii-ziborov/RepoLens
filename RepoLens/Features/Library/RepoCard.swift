import SwiftUI

struct RepoCard: View {
    let item: LibraryItem
    var selected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.name)
                        .font(.headline)
                        .foregroundStyle(LensTheme.ink)
                    Text(item.subtitle)
                        .font(.caption)
                        .foregroundStyle(LensTheme.muted)
                }
                Spacer()
                GlowBadge(text: originLabel, tint: originTint)
            }
            HStack(spacing: 10) {
                metric("\(item.fileCount)", "files")
                metric("\(item.nodeCount)", "nodes")
                metric("\(item.edgeCount)", "edges")
                if let language = item.languageHint {
                    GlowBadge(text: language, tint: LensTheme.languageColor(language))
                }
            }
        }
        .padding(14)
        .background(
            selected ? LensTheme.accent.opacity(0.10) : LensTheme.elevated,
            in: RoundedRectangle(cornerRadius: 18, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(selected ? LensTheme.accent.opacity(0.7) : LensTheme.stroke.opacity(0.7), lineWidth: 1)
        }
    }

    private var originLabel: String {
        switch item.origin {
        case .git: "Git"
        case .zip: "Zip"
        case .graphFile: "Graph"
        case .sample: "Sample"
        case .catalog: "Family"
        }
    }

    private var originTint: Color {
        switch item.origin {
        case .git: LensTheme.accent
        case .zip: LensTheme.gold
        case .graphFile: LensTheme.violet
        case .sample: LensTheme.magenta
        case .catalog: LensTheme.mint
        }
    }

    private func metric(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value)
                .font(.subheadline.weight(.semibold).monospacedDigit())
            Text(label)
                .font(.caption2)
                .foregroundStyle(LensTheme.muted)
        }
    }
}
