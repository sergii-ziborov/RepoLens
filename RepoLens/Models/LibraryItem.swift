import Foundation

enum LibraryOrigin: String, Codable, Hashable, Sendable {
    case git
    case zip
    case graphFile
    case sample
    case catalog
}

struct LibraryItem: Identifiable, Hashable, Codable, Sendable {
    var id: UUID
    var name: String
    var owner: String? = nil
    var host: String? = nil
    var remoteURL: String? = nil
    var defaultBranch: String? = nil
    var origin: LibraryOrigin
    var languageHint: String? = nil
    var addedAt: Date
    var lastOpenedAt: Date? = nil
    var nodeCount: Int
    var edgeCount: Int
    var fileCount: Int
    var buildMilliseconds: Double
    var revision: String? = nil
    var notes: String? = nil

    var subtitle: String {
        if let owner, let host {
            return "\(host)/\(owner)"
        }
        if let owner {
            return owner
        }
        switch origin {
        case .git: return "Git clone"
        case .zip: return "Imported archive"
        case .graphFile: return "Weavatrix graph"
        case .sample: return "Built-in sample"
        case .catalog: return "Weavatrix family"
        }
    }
}

enum ColorMode: String, CaseIterable, Identifiable, Sendable {
    case language
    case community
    case kind
    case degree

    var id: String { rawValue }

    var title: String {
        switch self {
        case .language: "Language"
        case .community: "Community"
        case .kind: "Kind"
        case .degree: "Degree"
        }
    }
}

enum GraphLayer: String, CaseIterable, Identifiable, Sendable {
    case overview
    case symbols

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: "Files"
        case .symbols: "Symbols"
        }
    }
}

enum VisualizationMode: String, CaseIterable, Identifiable, Sendable {
    case graph
    case towers

    var id: String { rawValue }

    var title: String {
        switch self {
        case .graph: "Graph"
        case .towers: "Towers"
        }
    }
}
