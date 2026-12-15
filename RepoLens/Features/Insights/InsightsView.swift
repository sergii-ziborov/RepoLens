import SwiftUI

struct InsightsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            if let graph = model.graph {
                VStack(alignment: .leading, spacing: 18) {
                    if let health = graph.health {
                        healthSection(health)
                    }
                    if let architecture = graph.architecture {
                        architectureSection(architecture)
                    }
                    if graph.health == nil && graph.architecture == nil {
                        section("Health and architecture") {
                            Text("This graph has no health or architecture measurement yet.")
                                .font(.subheadline)
                                .foregroundStyle(LensTheme.muted)
                            Button("Measure now") {
                                Task { await model.rebuildSelected() }
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(LensTheme.cyan)
                        }
                    }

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
                    subtitle: "Build or import a repository to see health, architecture, god nodes, and modules."
                )
            }
        }
        .background(LensTheme.void)
        .navigationTitle("Insights")
    }

    private func healthSection(_ health: RepoHealth) -> some View {
        section("Health") {
            HStack(spacing: 8) {
                statusBadge(health.status)
                if health.cycles > 0 {
                    Text("\(health.cycles) cycles")
                        .font(.caption)
                        .foregroundStyle(LensTheme.gold)
                }
                Spacer()
            }
            if !health.reason.isEmpty {
                Text(health.reason)
                    .font(.caption)
                    .foregroundStyle(LensTheme.muted)
            }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                metric("Dependencies", health.dependencies.status, detail: "\(health.dependencies.findingsTotal) findings")
                metric("Runtime", health.runtime.status, detail: "\(health.runtime.filesScanned) files")
                metric("Tests", health.testsStatus, detail: health.testsReason.isEmpty ? "Not measured" : health.testsReason)
                metric("Diagnostics", "\(health.diagnostics)", detail: "Parser notes")
            }
            findings(health.dependencies.findings + health.runtime.findings)
        }
    }

    private func architectureSection(_ architecture: RepoArchitecture) -> some View {
        section("Architecture") {
            HStack(spacing: 8) {
                statusBadge(architecture.contractState)
                Text(architecture.enforceable ? "Contract enforced" : "No contract file")
                    .font(.caption)
                    .foregroundStyle(LensTheme.muted)
                Spacer()
            }
            if !architecture.reason.isEmpty {
                Text(architecture.reason)
                    .font(.caption)
                    .foregroundStyle(LensTheme.muted)
            }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                metric("Components", "\(architecture.componentsTotal)", detail: architecture.status.isEmpty ? "Observed" : architecture.status)
                metric("Packages", "\(architecture.packagesTotal)", detail: "Manifests")
                metric("Edges", "\(architecture.edgesTotal)", detail: "Cross-component")
                metric("Cycles", "\(architecture.cyclesTotal)", detail: "Candidates")
            }
            if !architecture.hypotheses.isEmpty {
                Text("Hypotheses")
                    .font(.subheadline.weight(.semibold))
                ForEach(architecture.hypotheses) { item in
                    row(
                        color: statusColor(item.status),
                        title: phrase(item.name),
                        detail: "\(phrase(item.status)) · \(phrase(item.dimension))"
                    )
                }
            }
            if !architecture.components.isEmpty {
                Text("Components")
                    .font(.subheadline.weight(.semibold))
                ForEach(architecture.components) { component in
                    row(
                        color: LensTheme.violet,
                        title: component.path.isEmpty ? "(root)" : component.path,
                        detail: "\(component.files) files"
                    )
                }
            }
            if !architecture.coupling.isEmpty {
                Text("Coupling")
                    .font(.subheadline.weight(.semibold))
                ForEach(architecture.coupling) { edge in
                    row(
                        color: LensTheme.cyan,
                        title: "\(edge.from) → \(edge.to)",
                        detail: "\(phrase(edge.relation)) · \(edge.occurrences)"
                    )
                }
            }
            if !architecture.packages.isEmpty {
                Text("Packages")
                    .font(.subheadline.weight(.semibold))
                ForEach(architecture.packages) { package in
                    row(
                        color: LensTheme.gold,
                        title: package.name,
                        detail: package.ecosystem.isEmpty ? package.path : "\(package.ecosystem) · \(package.path)"
                    )
                }
            }
            if !architecture.violationSamples.isEmpty {
                Text("Violations")
                    .font(.subheadline.weight(.semibold))
                ForEach(architecture.violationSamples) { item in
                    row(color: LensTheme.coral, title: phrase(item.rule), detail: phrase(item.detail))
                }
            }
        }
    }

    private func findings(_ items: [HealthFinding]) -> some View {
        ForEach(items.prefix(12)) { item in
            let place = [item.file, item.package].filter { !$0.isEmpty }.joined(separator: " · ")
            row(
                color: statusColor(item.severity),
                title: item.message.isEmpty ? phrase(item.rule) : item.message,
                detail: [phrase(item.severity), place, item.line.map { "line \($0)" } ?? ""]
                    .filter { !$0.isEmpty }
                    .joined(separator: " · ")
            )
        }
    }

    private func metric(_ title: String, _ value: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(LensTheme.muted)
            Text(phrase(value))
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
            Text(detail)
                .font(.caption2)
                .foregroundStyle(LensTheme.muted)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(LensTheme.elevated, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func statusBadge(_ status: String) -> some View {
        Text(phrase(status))
            .font(.caption.weight(.bold))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(statusColor(status).opacity(0.2), in: Capsule())
            .foregroundStyle(statusColor(status))
    }

    private func statusColor(_ status: String) -> Color {
        switch status.uppercased() {
        case "PASS", "SUPPORTED", "COMPLETE":
            LensTheme.mint
        case "REVIEW", "CANDIDATE", "NOT_CONFIGURED", "NOT_MEASURED", "MEDIUM", "LOW":
            LensTheme.gold
        case "FAIL", "BLOCKED", "INCOMPLETE", "HIGH", "CRITICAL":
            LensTheme.coral
        default:
            LensTheme.muted
        }
    }

    private func phrase(_ raw: String) -> String {
        raw.replacingOccurrences(of: "_", with: " ").capitalized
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
