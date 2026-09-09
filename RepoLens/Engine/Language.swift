import Foundation

enum SourceLanguage: String, Hashable, Sendable {
    case swift
    case typescript
    case tsx
    case javascript
    case jsx
    case python
    case go
    case rust
    case java
    case kotlin
    case csharp
    case c
    case cpp
    case ruby
    case php
    case html
    case css
    case json
    case yaml
    case markdown
    case sql
    case shell
    case graphql
    case protobuf
    case terraform
    case unknown

    var displayName: String {
        switch self {
        case .csharp: "C#"
        case .cpp: "C++"
        case .tsx: "TSX"
        case .jsx: "JSX"
        default: rawValue.capitalized
        }
    }

    static func from(path: String) -> SourceLanguage {
        let ext = URL(fileURLWithPath: path).pathExtension.lowercased()
        switch ext {
        case "swift": return .swift
        case "ts": return .typescript
        case "tsx": return .tsx
        case "js", "mjs", "cjs": return .javascript
        case "jsx": return .jsx
        case "py": return .python
        case "go": return .go
        case "rs": return .rust
        case "java": return .java
        case "kt", "kts": return .kotlin
        case "cs": return .csharp
        case "c", "h": return .c
        case "cc", "cpp", "cxx", "hpp", "hh": return .cpp
        case "rb": return .ruby
        case "php": return .php
        case "html", "htm", "vue", "svelte": return .html
        case "css", "scss", "sass", "less": return .css
        case "json", "jsonc": return .json
        case "yml", "yaml": return .yaml
        case "md", "mdx", "markdown": return .markdown
        case "sql": return .sql
        case "sh", "bash", "zsh": return .shell
        case "graphql", "gql": return .graphql
        case "proto": return .protobuf
        case "tf", "hcl": return .terraform
        default: return .unknown
        }
    }

    var isCode: Bool {
        switch self {
        case .unknown, .json, .yaml, .markdown, .html, .css: return false
        default: return true
        }
    }
}

enum ScanSkip {
    static let directoryNames: Set<String> = [
        ".git", ".hg", ".svn", ".jj",
        "node_modules", "vendor", "Pods", "Carthage",
        ".build", "build", "dist", "out", "coverage",
        "DerivedData", "xcuserdata", "target",
        "__pycache__", ".next", ".nuxt", ".turbo",
        ".venv", "venv", "env", ".tox",
        "Pods", ".gradle", ".idea", ".vscode"
    ]

    static let fileSuffixes: [String] = [
        ".png", ".jpg", ".jpeg", ".gif", ".webp", ".ico", ".pdf",
        ".zip", ".gz", ".tar", ".bz2", ".7z",
        ".mp4", ".mov", ".mp3", ".wav",
        ".woff", ".woff2", ".ttf", ".otf",
        ".a", ".o", ".so", ".dylib", ".wasm",
        ".lock", ".xcuserstate"
    ]

    static func shouldSkip(directoryName: String) -> Bool {
        directoryNames.contains(directoryName)
    }

    static func shouldSkip(fileName: String) -> Bool {
        if fileName.hasPrefix(".") && fileName != ".gitignore" { return true }
        let lower = fileName.lowercased()
        return fileSuffixes.contains { lower.hasSuffix($0) }
    }
}
