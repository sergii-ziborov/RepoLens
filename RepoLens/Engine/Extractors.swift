import Foundation

struct ExtractedSymbol: Hashable, Sendable {
    var name: String
    var kind: NodeKind
    var line: Int
}

struct ExtractedImport: Hashable, Sendable {
    var spec: String
    var isRelative: Bool
    var line: Int
}

struct ExtractedCall: Hashable, Sendable {
    var name: String
    var line: Int
}

struct ExtractedEndpoint: Hashable, Sendable {
    var method: String
    var path: String
    var line: Int
}

struct FileExtraction: Sendable {
    var symbols: [ExtractedSymbol]
    var imports: [ExtractedImport]
    var calls: [ExtractedCall]
    var endpoints: [ExtractedEndpoint]
    var headings: [ExtractedSymbol]
}

enum SourceExtractor {
    static func extract(path: String, source: String, language: SourceLanguage) -> FileExtraction {
        let lines = source.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var symbols: [ExtractedSymbol] = []
        var imports: [ExtractedImport] = []
        var calls: [ExtractedCall] = []
        var endpoints: [ExtractedEndpoint] = []
        var headings: [ExtractedSymbol] = []

        for (index, line) in lines.enumerated() {
            let lineNumber = index + 1
            let trimmed = stripComment(line, language: language)

            if let item = importMatch(trimmed, language: language) {
                imports.append(ExtractedImport(spec: item.spec, isRelative: item.relative, line: lineNumber))
            }
            if let symbol = symbolMatch(trimmed, language: language) {
                symbols.append(ExtractedSymbol(name: symbol.name, kind: symbol.kind, line: lineNumber))
            }
            if language == .markdown, let heading = markdownHeading(trimmed) {
                headings.append(ExtractedSymbol(name: heading, kind: .heading, line: lineNumber))
            }
            for call in callMatches(trimmed, language: language) {
                calls.append(ExtractedCall(name: call, line: lineNumber))
            }
            if let endpoint = endpointMatch(trimmed) {
                endpoints.append(ExtractedEndpoint(method: endpoint.method, path: endpoint.path, line: lineNumber))
            }
        }

        return FileExtraction(symbols: symbols, imports: imports, calls: calls, endpoints: endpoints, headings: headings)
    }

    private static func stripComment(_ line: String, language: SourceLanguage) -> String {
        var value = line
        switch language {
        case .python, .shell, .yaml, .terraform:
            if let range = value.range(of: "#"), !value.trimmingCharacters(in: .whitespaces).hasPrefix("#") {
                // keep full line for headings; strip trailing comments only for code
            }
            if let range = value.range(of: " #") {
                value = String(value[..<range.lowerBound])
            }
        case .swift, .go, .rust, .javascript, .typescript, .tsx, .jsx, .java, .kotlin, .csharp, .c, .cpp, .graphql:
            if let range = value.range(of: "//") {
                value = String(value[..<range.lowerBound])
            }
        default:
            break
        }
        return value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func importMatch(_ line: String, language: SourceLanguage) -> (spec: String, relative: Bool)? {
        switch language {
        case .swift:
            if let spec = firstMatch(#"^import\s+([A-Za-z0-9_\.]+)"#, in: line) {
                return (spec, false)
            }
        case .python:
            if let spec = firstMatch(#"^from\s+([A-Za-z0-9_\.]+)\s+import"#, in: line) {
                return (spec, spec.hasPrefix("."))
            }
            if let spec = firstMatch(#"^import\s+([A-Za-z0-9_\.]+)"#, in: line) {
                return (spec, spec.hasPrefix("."))
            }
        case .go:
            if let spec = firstMatch(#"import\s+"([^"]+)""#, in: line) {
                return (spec, spec.hasPrefix(".") || spec.hasPrefix("/"))
            }
            if let spec = firstMatch(#""([^"]+)""#, in: line), line.contains("import") || looksLikeGoImport(spec) {
                return (spec, spec.hasPrefix("."))
            }
        case .rust:
            if let spec = firstMatch(#"^use\s+([A-Za-z0-9_:]+)"#, in: line) {
                return (spec.replacingOccurrences(of: "::", with: "/"), spec.hasPrefix("crate") || spec.hasPrefix("super") || spec.hasPrefix("self"))
            }
            if let spec = firstMatch(#"^mod\s+([A-Za-z0-9_]+)"#, in: line) {
                return (spec, true)
            }
        case .javascript, .typescript, .tsx, .jsx:
            if let spec = firstMatch(#"(?:from|require\()\s*['"]([^'"]+)['"]"#, in: line) {
                return (spec, spec.hasPrefix(".") || spec.hasPrefix("/"))
            }
            if let spec = firstMatch(#"^import\s+['"]([^'"]+)['"]"#, in: line) {
                return (spec, spec.hasPrefix(".") || spec.hasPrefix("/"))
            }
        case .java, .kotlin:
            if let spec = firstMatch(#"^import\s+([A-Za-z0-9_\.\*]+)"#, in: line) {
                return (spec, false)
            }
        case .csharp:
            if let spec = firstMatch(#"^using\s+([A-Za-z0-9_\.]+)"#, in: line) {
                return (spec, false)
            }
        case .c, .cpp:
            if let spec = firstMatch(#"^#include\s+[<"]([^>"]+)[>"]"#, in: line) {
                return (spec, spec.contains("."))
            }
        case .ruby:
            if let spec = firstMatch(#"require(?:_relative)?\s+['"]([^'"]+)['"]"#, in: line) {
                return (spec, line.contains("require_relative") || spec.hasPrefix("."))
            }
        case .php:
            if let spec = firstMatch(#"(?:require|include)(?:_once)?\s+['"]([^'"]+)['"]"#, in: line) {
                return (spec, spec.hasPrefix(".") || spec.hasPrefix("/"))
            }
            if let spec = firstMatch(#"^use\s+([A-Za-z0-9_\\]+)"#, in: line) {
                return (spec, false)
            }
        case .graphql:
            if let spec = firstMatch(#"^#import\s+['"]([^'"]+)['"]"#, in: line) {
                return (spec, true)
            }
        case .protobuf:
            if let spec = firstMatch(#"^import\s+['"]([^'"]+)['"]"#, in: line) {
                return (spec, true)
            }
        case .terraform:
            if let spec = firstMatch(#"source\s*=\s*['"]([^'"]+)['"]"#, in: line) {
                return (spec, spec.hasPrefix(".") || spec.hasPrefix("/"))
            }
        default:
            break
        }
        return nil
    }

    private static func symbolMatch(_ line: String, language: SourceLanguage) -> (name: String, kind: NodeKind)? {
        switch language {
        case .swift:
            if let name = firstMatch(#"\b(?:func)\s+([A-Za-z_][A-Za-z0-9_]*)"#, in: line) {
                return (name, line.contains("func") && line.contains("(") ? .function : .function)
            }
            if let name = firstMatch(#"\bstruct\s+([A-Za-z_][A-Za-z0-9_]*)"#, in: line) { return (name, .structType) }
            if let name = firstMatch(#"\bclass\s+([A-Za-z_][A-Za-z0-9_]*)"#, in: line) { return (name, .classType) }
            if let name = firstMatch(#"\benum\s+([A-Za-z_][A-Za-z0-9_]*)"#, in: line) { return (name, .enumType) }
            if let name = firstMatch(#"\bprotocol\s+([A-Za-z_][A-Za-z0-9_]*)"#, in: line) { return (name, .protocolType) }
        case .python:
            if let name = firstMatch(#"^def\s+([A-Za-z_][A-Za-z0-9_]*)"#, in: line) { return (name, .function) }
            if let name = firstMatch(#"^class\s+([A-Za-z_][A-Za-z0-9_]*)"#, in: line) { return (name, .classType) }
        case .go:
            if let name = firstMatch(#"^func\s+(?:\([^)]+\)\s*)?([A-Za-z_][A-Za-z0-9_]*)"#, in: line) {
                return (name, line.contains(") ") ? .method : .function)
            }
            if let name = firstMatch(#"^type\s+([A-Za-z_][A-Za-z0-9_]*)\s+struct"#, in: line) { return (name, .structType) }
            if let name = firstMatch(#"^type\s+([A-Za-z_][A-Za-z0-9_]*)\s+interface"#, in: line) { return (name, .protocolType) }
        case .rust:
            if let name = firstMatch(#"\bfn\s+([A-Za-z_][A-Za-z0-9_]*)"#, in: line) { return (name, .function) }
            if let name = firstMatch(#"\bstruct\s+([A-Za-z_][A-Za-z0-9_]*)"#, in: line) { return (name, .structType) }
            if let name = firstMatch(#"\benum\s+([A-Za-z_][A-Za-z0-9_]*)"#, in: line) { return (name, .enumType) }
            if let name = firstMatch(#"\btrait\s+([A-Za-z_][A-Za-z0-9_]*)"#, in: line) { return (name, .trait) }
        case .javascript, .typescript, .tsx, .jsx:
            if let name = firstMatch(#"(?:function|class)\s+([A-Za-z_][A-Za-z0-9_]*)"#, in: line) {
                return (name, line.contains("class") ? .classType : .function)
            }
            if let name = firstMatch(#"(?:export\s+)?(?:const|let|var)\s+([A-Za-z_][A-Za-z0-9_]*)\s*="#, in: line) {
                return (name, .constant)
            }
            if let name = firstMatch(#"([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(?:async\s*)?\("#, in: line) {
                return (name, .function)
            }
        case .java, .kotlin:
            if let name = firstMatch(#"\bclass\s+([A-Za-z_][A-Za-z0-9_]*)"#, in: line) { return (name, .classType) }
            if let name = firstMatch(#"\binterface\s+([A-Za-z_][A-Za-z0-9_]*)"#, in: line) { return (name, .protocolType) }
            if let name = firstMatch(#"\b(?:fun|void|int|String|boolean)\s+([A-Za-z_][A-Za-z0-9_]*)\s*\("#, in: line) {
                return (name, .function)
            }
        case .csharp:
            if let name = firstMatch(#"\bclass\s+([A-Za-z_][A-Za-z0-9_]*)"#, in: line) { return (name, .classType) }
            if let name = firstMatch(#"\binterface\s+([A-Za-z_][A-Za-z0-9_]*)"#, in: line) { return (name, .protocolType) }
            if let name = firstMatch(#"\b(?:public|private|internal|protected).*\s+([A-Za-z_][A-Za-z0-9_]*)\s*\("#, in: line) {
                return (name, .method)
            }
        default:
            break
        }
        return nil
    }

    private static func callMatches(_ line: String, language: SourceLanguage) -> [String] {
        guard language.isCode else { return [] }
        let regex = try? NSRegularExpression(pattern: #"\b([A-Za-z_][A-Za-z0-9_]*)\s*\("#)
        guard let regex else { return [] }
        let range = NSRange(line.startIndex..<line.endIndex, in: line)
        let keywords: Set<String> = [
            "if", "for", "while", "switch", "catch", "return", "func", "function",
            "def", "fn", "class", "struct", "enum", "protocol", "trait", "guard",
            "init", "super", "self", "this", "new", "typeof", "sizeof", "match"
        ]
        return regex.matches(in: line, range: range).compactMap { match in
            guard let range = Range(match.range(at: 1), in: line) else { return nil }
            let name = String(line[range])
            if keywords.contains(name) { return nil }
            return name
        }
    }

    private static func endpointMatch(_ line: String) -> (method: String, path: String)? {
        let patterns: [(String, String)] = [
            (#"(?:app|router|route)\.(get|post|put|delete|patch|options|head)\(\s*['"]([^'"]+)['"]"#, ""),
            (#"@(?:app|router)\.(get|post|put|delete|patch)\(\s*['"]([^'"]+)['"]"#, ""),
            (#"@(Get|Post|Put|Delete|Patch|HTTP)\(\s*['"]([^'"]+)['"]"#, ""),
            (#"\.(get|post|put|delete|patch)\(\s*['"]([^'"]+)['"]"#, ""),
            (#"Handle(?:Func)?\(\s*['"]([^'"]+)['"]"#, "ANY"),
            (#"\.(?:path|Path)\(\s*['"]([^'"]+)['"]"#, "ANY")
        ]
        for (pattern, forcedMethod) in patterns {
            if forcedMethod == "ANY" {
                if let path = firstMatch(pattern, in: line), path.hasPrefix("/") {
                    return ("ANY", path)
                }
            } else if let match = twoGroups(pattern, in: line) {
                let method = match.0.uppercased()
                let path = match.1
                if path.hasPrefix("/") || path.contains(":") {
                    return (method, path)
                }
            }
        }
        if let path = firstMatch(#"['"](/(?:api|v\d+)[^'"]*)['"]"#, in: line) {
            return ("ANY", path)
        }
        return nil
    }

    private static func markdownHeading(_ line: String) -> String? {
        guard line.hasPrefix("#") else { return nil }
        return line.drop(while: { $0 == "#" || $0 == " " }).trimmingCharacters(in: .whitespaces)
            .nilIfEmpty
    }

    private static func looksLikeGoImport(_ spec: String) -> Bool {
        spec.contains(".") && !spec.contains(" ") && !spec.hasSuffix(".go")
    }

    private static func firstMatch(_ pattern: String, in line: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(line.startIndex..<line.endIndex, in: line)
        guard let match = regex.firstMatch(in: line, range: range), match.numberOfRanges > 1,
              let capture = Range(match.range(at: 1), in: line) else { return nil }
        return String(line[capture])
    }

    private static func twoGroups(_ pattern: String, in line: String) -> (String, String)? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(line.startIndex..<line.endIndex, in: line)
        guard let match = regex.firstMatch(in: line, range: range), match.numberOfRanges > 2,
              let a = Range(match.range(at: 1), in: line),
              let b = Range(match.range(at: 2), in: line) else { return nil }
        return (String(line[a]), String(line[b]))
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
