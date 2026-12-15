import Foundation

enum NodeKind: String, Codable, Hashable, CaseIterable, Sendable {
    case repository
    case package
    case file
    case function
    case method
    case structType = "struct"
    case classType = "class"
    case enumType = "enum"
    case protocolType = "protocol"
    case trait
    case constant
    case variable
    case field
    case endpoint
    case heading
    case external
    case unknown

    var title: String {
        switch self {
        case .repository: "Repository"
        case .package: "Package"
        case .file: "File"
        case .function: "Function"
        case .method: "Method"
        case .structType: "Struct"
        case .classType: "Class"
        case .enumType: "Enum"
        case .protocolType: "Protocol"
        case .trait: "Trait"
        case .constant: "Constant"
        case .variable: "Variable"
        case .field: "Field"
        case .endpoint: "Endpoint"
        case .heading: "Heading"
        case .external: "External"
        case .unknown: "Unknown"
        }
    }

    var isSymbol: Bool {
        switch self {
        case .function, .method, .structType, .classType, .enumType, .protocolType, .trait, .constant, .variable, .field, .endpoint, .heading:
            true
        default:
            false
        }
    }

    static func infer(from raw: String?) -> NodeKind {
        guard let raw, !raw.isEmpty else { return .unknown }
        let value = raw.lowercased()
        if let match = NodeKind(rawValue: value) { return match }
        switch value {
        case "code": return .file
        case "dir", "directory", "module", "folder": return .package
        case "fn", "func": return .function
        case "interface": return .protocolType
        case "type", "typedef", "type_alias", "typealias": return .structType
        case "var": return .variable
        case "const", "static", "config_key": return .constant
        case "route", "api": return .endpoint
        case "repo": return .repository
        case "service": return .classType
        case "column", "property": return .field
        default: return .unknown
        }
    }
}

enum RelationKind: String, Codable, Hashable, CaseIterable, Sendable {
    case contains
    case imports
    case calls
    case references
    case inherits
    case implements
    case exposes
    case consumes
    case method
    case reExports = "re_exports"
    case unknown

    var title: String {
        switch self {
        case .contains: "Contains"
        case .imports: "Imports"
        case .calls: "Calls"
        case .references: "References"
        case .inherits: "Inherits"
        case .implements: "Implements"
        case .exposes: "Exposes"
        case .consumes: "Consumes"
        case .method: "Method"
        case .reExports: "Re-exports"
        case .unknown: "Related"
        }
    }

    var isStructural: Bool { self == .contains }

    static func infer(from raw: String?) -> RelationKind {
        guard let raw else { return .unknown }
        if let match = RelationKind(rawValue: raw) { return match }
        switch raw.lowercased() {
        case "import", "depends", "depends_on": return .imports
        case "call", "invokes": return .calls
        case "extends": return .inherits
        case "export", "reexport": return .reExports
        case "reads", "writes", "configures", "mounts", "binds", "deploys": return .references
        case "publishes": return .exposes
        default: return .unknown
        }
    }
}

enum EvidenceConfidence: String, Codable, Hashable, Sendable {
    case extracted = "EXTRACTED"
    case resolved = "RESOLVED"
    case inferred = "INFERRED"
    case exact = "EXACT"
    case high = "HIGH"
    case medium = "MEDIUM"
    case low = "LOW"

    static func infer(from raw: String?) -> EvidenceConfidence {
        guard let raw else { return .extracted }
        if let match = EvidenceConfidence(rawValue: raw.uppercased()) { return match }
        switch raw.lowercased() {
        case "exact": return .exact
        case "high": return .high
        case "medium": return .medium
        case "low": return .low
        default: return .extracted
        }
    }
}

struct GraphNode: Identifiable, Hashable, Codable, Sendable {
    var id: String
    var label: String
    var kind: NodeKind
    var language: String?
    var sourceFile: String?
    var sourceLocation: String?
    var community: Int
    var inDegree: Int
    var outDegree: Int
    var lineCount: Int
    var attributes: [String: String]

    var degree: Int { inDegree + outDegree }

    var displayPath: String {
        sourceFile ?? id
    }

    init(
        id: String,
        label: String,
        kind: NodeKind,
        language: String? = nil,
        sourceFile: String? = nil,
        sourceLocation: String? = nil,
        community: Int = 0,
        inDegree: Int = 0,
        outDegree: Int = 0,
        lineCount: Int = 1,
        attributes: [String: String] = [:]
    ) {
        self.id = id
        self.label = label
        self.kind = kind
        self.language = language
        self.sourceFile = sourceFile
        self.sourceLocation = sourceLocation
        self.community = community
        self.inDegree = inDegree
        self.outDegree = outDegree
        self.lineCount = max(1, lineCount)
        self.attributes = attributes
    }
}

struct GraphEdge: Identifiable, Hashable, Codable, Sendable {
    var id: String
    var source: String
    var target: String
    var relation: RelationKind
    var confidence: EvidenceConfidence

    init(
        source: String,
        target: String,
        relation: RelationKind,
        confidence: EvidenceConfidence = .extracted
    ) {
        self.id = "\(source)|\(relation.rawValue)|\(target)"
        self.source = source
        self.target = target
        self.relation = relation
        self.confidence = confidence
    }
}

struct GraphStats: Hashable, Codable, Sendable {
    var nodeCount: Int
    var edgeCount: Int
    var fileCount: Int
    var symbolCount: Int
    var languages: [String: Int]
    var kinds: [String: Int]
    var relations: [String: Int]
    var buildMilliseconds: Double
    var truncatedFiles: Bool
}

struct GodNode: Hashable, Codable, Sendable, Identifiable {
    var id: String
    var label: String
    var kind: NodeKind
    var language: String?
    var degree: Int
    var inDegree: Int
    var outDegree: Int
}

struct GraphCommunity: Hashable, Codable, Sendable, Identifiable {
    var id: Int
    var size: Int
    var label: String
    var languages: [String]
    var sample: [String]
}

struct ModuleBucket: Hashable, Codable, Sendable, Identifiable {
    var id: String { path }
    var path: String
    var files: Int
    var symbols: Int
    var internalEdges: Int
    var externalEdges: Int
}

struct EndpointRecord: Hashable, Codable, Sendable, Identifiable {
    var id: String
    var method: String
    var path: String
    var file: String
    var line: String?
}

struct HealthFinding: Hashable, Codable, Sendable, Identifiable {
    var severity: String
    var rule: String
    var message: String
    var file: String
    var line: Int?
    var package: String

    var id: String { "\(severity)|\(rule)|\(file)|\(line ?? 0)|\(package)|\(message)" }
}

struct HealthFacet: Hashable, Codable, Sendable {
    var status: String
    var declared: Int
    var filesScanned: Int
    var findingsTotal: Int
    var findings: [HealthFinding]
}

struct RepoHealth: Hashable, Codable, Sendable {
    var status: String
    var reason: String
    var dependencies: HealthFacet
    var runtime: HealthFacet
    var testsStatus: String
    var testsReason: String
    var cycles: Int
    var diagnostics: Int
}

struct ArchitectureComponent: Hashable, Codable, Sendable, Identifiable {
    var path: String
    var files: Int
    var id: String { path.isEmpty ? "(root)" : path }
}

struct ArchitecturePackage: Hashable, Codable, Sendable, Identifiable {
    var name: String
    var path: String
    var ecosystem: String
    var id: String { "\(ecosystem):\(path):\(name)" }
}

struct ArchitectureCoupling: Hashable, Codable, Sendable, Identifiable {
    var from: String
    var to: String
    var relation: String
    var occurrences: Int
    var id: String { "\(from)->\(to):\(relation)" }
}

struct ArchitectureHypothesis: Hashable, Codable, Sendable, Identifiable {
    var name: String
    var status: String
    var dimension: String
    var id: String { "\(dimension):\(name)" }
}

struct ArchitectureViolation: Hashable, Codable, Sendable, Identifiable {
    var rule: String
    var detail: String
    var id: String { "\(rule)|\(detail)" }
}

struct RepoArchitecture: Hashable, Codable, Sendable {
    var contractState: String
    var enforceable: Bool
    var violations: Int
    var violationSamples: [ArchitectureViolation]
    var status: String
    var componentsTotal: Int
    var components: [ArchitectureComponent]
    var packagesTotal: Int
    var packages: [ArchitecturePackage]
    var edgesTotal: Int
    var coupling: [ArchitectureCoupling]
    var cyclesTotal: Int
    var hypotheses: [ArchitectureHypothesis]
    var reason: String
}

struct RepoGraph: Hashable, Codable, Sendable {
    var repositoryName: String
    var revision: String?
    var nodes: [GraphNode]
    var edges: [GraphEdge]
    var stats: GraphStats
    var godNodes: [GodNode]
    var communities: [GraphCommunity]
    var modules: [ModuleBucket]
    var endpoints: [EndpointRecord]
    var truncatedToTopFiles: Int?
    var health: RepoHealth?
    var architecture: RepoArchitecture?

    var nodeByID: [String: GraphNode] {
        Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, $0) })
    }

    func node(_ id: String) -> GraphNode? {
        nodeByID[id]
    }

    func outgoing(from id: String, relations: Set<RelationKind>? = nil) -> [GraphEdge] {
        edges.filter { edge in
            edge.source == id && (relations == nil || relations!.contains(edge.relation))
        }
    }

    func incoming(to id: String, relations: Set<RelationKind>? = nil) -> [GraphEdge] {
        edges.filter { edge in
            edge.target == id && (relations == nil || relations!.contains(edge.relation))
        }
    }

    func neighbors(of id: String, relations: Set<RelationKind>? = nil) -> [String] {
        var seen = Set<String>()
        var ordered: [String] = []
        for edge in outgoing(from: id, relations: relations) + incoming(to: id, relations: relations) {
            let other = edge.source == id ? edge.target : edge.source
            if seen.insert(other).inserted {
                ordered.append(other)
            }
        }
        return ordered
    }

    func files() -> [GraphNode] {
        nodes.filter { $0.kind == .file }
    }

    func overviewNodes(limit: Int = 900) -> [GraphNode] {
        let files = files().sorted { $0.degree > $1.degree }
        let packages = nodes.filter { $0.kind == .package }
        let externals = nodes.filter { $0.kind == .external }
        var selected = Array(files.prefix(limit))
        selected.append(contentsOf: packages)
        selected.append(contentsOf: externals.prefix(80))
        if let repo = nodes.first(where: { $0.kind == .repository }) {
            selected.append(repo)
        }
        return selected
    }
}
