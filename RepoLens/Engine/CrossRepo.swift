import Foundation

struct CrossRepoHit: Hashable, Sendable, Identifiable {
    var id: String { "\(kind)-\(label)-\(left)-\(right)" }
    var kind: String
    var label: String
    var left: String
    var right: String
    var detail: String
}

enum CrossRepo {
    static func intersections(graphs: [(String, RepoGraph)]) -> [CrossRepoHit] {
        guard graphs.count >= 2 else { return [] }
        var hits: [CrossRepoHit] = []

        var crates: [String: [String]] = [:]
        var endpoints: [String: [String]] = [:]
        var symbols: [String: [String]] = [:]

        for (name, graph) in graphs {
            for node in graph.nodes where node.kind == .external {
                let crate = node.label.split(separator: "/").first.map(String.init) ?? node.label
                crates[crate, default: []].append(name)
            }
            for endpoint in graph.endpoints {
                endpoints["\(endpoint.method) \(endpoint.path)", default: []].append(name)
            }
            for node in graph.nodes where node.kind.isSymbol {
                let bare = node.label.replacingOccurrences(of: "()", with: "")
                if bare.count >= 4 {
                    symbols[bare, default: []].append(name)
                }
            }
            for (nameB, graphB) in graphs where nameB != name {
                for node in graph.nodes where node.kind == .external {
                    let crate = node.label.lowercased()
                    if crate.contains(nameB.lowercased()) || nameB.lowercased().contains(crate) {
                        hits.append(
                            CrossRepoHit(
                                kind: "crate",
                                label: node.label,
                                left: name,
                                right: nameB,
                                detail: "\(name) imports \(node.label), which looks like \(nameB)"
                            )
                        )
                    }
                }
            }
        }

        for (crate, repos) in crates {
            let unique = Array(Set(repos)).sorted()
            if unique.count >= 2 {
                hits.append(
                    CrossRepoHit(
                        kind: "shared-dep",
                        label: crate,
                        left: unique[0],
                        right: unique[1],
                        detail: "Shared by \(unique.joined(separator: ", "))"
                    )
                )
            }
        }
        for (route, repos) in endpoints {
            let unique = Array(Set(repos)).sorted()
            if unique.count >= 2 {
                hits.append(
                    CrossRepoHit(
                        kind: "endpoint",
                        label: route,
                        left: unique[0],
                        right: unique[1],
                        detail: "Same route shape in \(unique.joined(separator: ", "))"
                    )
                )
            }
        }
        var symbolHits = 0
        for (symbol, repos) in symbols {
            let unique = Array(Set(repos)).sorted()
            if unique.count >= 2 {
                hits.append(
                    CrossRepoHit(
                        kind: "symbol",
                        label: symbol,
                        left: unique[0],
                        right: unique[1],
                        detail: "Same name in \(unique.joined(separator: ", "))"
                    )
                )
                symbolHits += 1
                if symbolHits >= 40 { break }
            }
        }

        var seen = Set<String>()
        return hits.filter { seen.insert($0.id).inserted }.sorted { $0.kind < $1.kind }
    }
}
