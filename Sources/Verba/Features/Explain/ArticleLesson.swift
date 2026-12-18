import Foundation

enum DiagramStepKind: String, Equatable, Sendable {
    case trigger
    case process
    case decision
    case storage
    case network
    case output

    static func parse(tag: String) -> DiagramStepKind? {
        switch tag.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) {
        case "trigger", "input", "start", "event", "user", "cli": .trigger
        case "process", "compute", "step", "worker", "build": .process
        case "decision", "check", "branch", "if", "gate", "verify": .decision
        case "store", "storage", "db", "database", "cache", "redis", "sql": .storage
        case "network", "api", "http", "service", "cloud", "rpc": .network
        case "output", "result", "response", "reply", "end": .output
        default: nil
        }
    }

    static func infer(from text: String) -> DiagramStepKind {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasSuffix("?") { return .decision }
        let lowered = trimmed.lowercased()
        let checks: [(words: [String], kind: DiagramStepKind)] = [
            (
                ["database", "postgres", "sqlite", "redis", "cache", "store", "save", "bucket", "index", "table"],
                .storage
            ),
            (["check", "validate", "verify", "if ", "branch", "decision", "valid?", "retry", "match"], .decision),
            (["api", "http", "endpoint", "webhook", "fetch", "request", "network", "socket", "cloud", "cdn"], .network),
            (["trigger", "user ", "client", "click", "speak", "input", "start", "cli", "command"], .trigger),
            (["return", "respond", "response", "output", "render", "publish", "emit", "notify"], .output),
        ]
        return checks.first { entry in entry.words.contains { lowered.contains($0) } }?.kind ?? .process
    }
}

/// A strict, structured lesson: what it is about, how it was done, what came out of it,
/// and a few short step names that can be drawn as a flow diagram.
struct ArticleLesson: Equatable {
    let about: String
    let how: [String]
    let results: [String]
    /// Short step names in order. Empty when there is nothing worth drawing.
    let diagram: [String]
    /// Optional outgoing arrow labels between consecutive `diagram` steps.
    var diagramEdges: [String] = []
    /// Optional semantic node kinds matching `diagram` steps.
    var diagramKinds: [DiagramStepKind] = []
    /// Three to six words naming the subject. Empty when the model gave none.
    var title = ""
    /// The single most important result. Empty when the model gave none.
    var headline = ""

    private static let notStated = "Not stated."
    private static let maxNodes = 6
    private static let maxLabelLength = 32
    private static let maxEdgeLength = 22
    private static let oneLineLimit = 72

    private enum Section: Hashable {
        case title
        case about
        case how
        case results
        case headline
        case diagram
    }

    // MARK: - Parsing

    /// Reads the labeled reply from the model. Returns nil when it didn't follow the format,
    /// so the caller can fall back to showing the reply as plain text.
    static func parse(_ text: String) -> ArticleLesson? {
        var sections: [Section: [String]] = [:]
        var current: Section?

        for rawLine in text.components(separatedBy: .newlines) {
            let line = clean(rawLine)
            guard !line.isEmpty else { continue }

            if let found = header(in: line) {
                current = found.section
                if !found.rest.isEmpty {
                    sections[found.section, default: []].append(found.rest)
                }
            } else if let current {
                sections[current, default: []].append(line)
            }
        }

        let about = (sections[.about] ?? []).joined(separator: " ")
        let how = items(sections[.how] ?? [])
        let results = items(sections[.results] ?? [])
        guard !about.isEmpty, !how.isEmpty || !results.isEmpty else { return nil }

        let parsedDiagram = parseDiagram(from: sections[.diagram] ?? [], fallback: how)
        return ArticleLesson(
            about: about,
            how: how,
            results: results,
            diagram: parsedDiagram.nodes,
            diagramEdges: parsedDiagram.edges,
            diagramKinds: parsedDiagram.kinds,
            title: oneLine(sections[.title]),
            headline: oneLine(sections[.headline])
        )
    }

    private static func oneLine(_ lines: [String]?) -> String {
        (lines ?? []).joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: ". "))
    }

    private static func header(in line: String) -> (section: Section, rest: String)? {
        let lowered = line.lowercased()
        let labels: [(name: String, section: Section)] = [
            ("title", .title), ("about", .about), ("how", .how), ("results", .results), ("result", .results),
            ("headline", .headline), ("diagram", .diagram)
        ]
        for label in labels where lowered.hasPrefix(label.name + ":") {
            let rest = String(line.dropFirst(label.name.count + 1)).trimmingCharacters(in: .whitespaces)
            return (label.section, rest)
        }
        return nil
    }

    /// Removes markdown the model sometimes adds, like **bold** and # headings.
    private static func clean(_ line: String) -> String {
        let plain = line.replacingOccurrences(of: "**", with: "")
        let trimmed = plain.trimmingCharacters(in: .whitespacesAndNewlines)
        return String(trimmed.drop(while: { $0 == "#" || $0 == " " }))
    }

    private static func stripBullet(_ line: String) -> String {
        var result = line
        if let range = result.range(of: #"^\s*([-•–*]|\d+[.)])\s+"#, options: .regularExpression) {
            result.removeSubrange(range)
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func isNotStated(_ text: String) -> Bool {
        text.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ". ")) == "not stated"
    }

    private static func items(_ lines: [String]) -> [String] {
        lines.map(stripBullet).filter { !$0.isEmpty && !isNotStated($0) }
    }

    // MARK: - Diagram steps

    private struct ParsedDiagram {
        let nodes: [String]
        let edges: [String]
        let kinds: [DiagramStepKind]
    }

    /// Uses the model's own "Diagram:" line when it gave one (including optional `[Tag]` roles and `-[edge]->` labels).
    /// Otherwise it shortens the How steps.
    private static func parseDiagram(from lines: [String], fallback: [String]) -> ParsedDiagram {
        let joined = lines.joined(separator: " > ")
        let split = splitDiagramChain(joined)

        var nodes: [String] = []
        var edges: [String] = []
        var kinds: [DiagramStepKind] = []

        for (index, rawNode) in split.nodes.enumerated() {
            let cleaned = stripBullet(rawNode)
            guard !cleaned.isEmpty, !isNotStated(cleaned) else { continue }
            let parsed = extractNodeTag(from: cleaned)
            let label = capLabel(parsed.label)
            guard !label.isEmpty else { continue }
            if !nodes.isEmpty, index - 1 < split.edges.count {
                edges.append(capEdge(split.edges[index - 1]))
            }
            nodes.append(label)
            kinds.append(parsed.kind ?? DiagramStepKind.infer(from: label))
        }

        if nodes.count >= 2 {
            let cappedNodes = Array(nodes.prefix(maxNodes))
            let cappedEdges = Array(edges.prefix(max(cappedNodes.count - 1, 0)))
            let cappedKinds = Array(kinds.prefix(cappedNodes.count))
            return ParsedDiagram(nodes: cappedNodes, edges: cappedEdges, kinds: cappedKinds)
        }
        guard fallback.count >= 2 else { return ParsedDiagram(nodes: [], edges: [], kinds: []) }
        let fallbackNodes = fallback.prefix(maxNodes).map(shortLabel)
        let fallbackKinds = fallbackNodes.map { DiagramStepKind.infer(from: $0) }
        return ParsedDiagram(nodes: fallbackNodes, edges: [], kinds: fallbackKinds)
    }

    private static func splitDiagramChain(_ input: String) -> (nodes: [String], edges: [String]) {
        let pattern = #"-\[([^\]]+)\]->|--\s*([^->]+?)\s*-->|->|>|→|;"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return ([input], [])
        }
        let source = input as NSString
        let matches = regex.matches(in: input, range: NSRange(location: 0, length: source.length))
        guard !matches.isEmpty else { return ([input], []) }

        var nodes: [String] = []
        var edges: [String] = []
        var cursor = 0

        for match in matches {
            let chunkRange = NSRange(location: cursor, length: match.range.location - cursor)
            nodes.append(source.substring(with: chunkRange))

            let bracketEdge = match.range(at: 1)
            let dashEdge = match.range(at: 2)
            if bracketEdge.location != NSNotFound {
                edges.append(source.substring(with: bracketEdge))
            } else if dashEdge.location != NSNotFound {
                edges.append(source.substring(with: dashEdge))
            } else {
                edges.append("")
            }
            cursor = match.range.location + match.range.length
        }
        nodes.append(source.substring(from: cursor))
        return (nodes, edges)
    }

    private static func extractNodeTag(from text: String) -> (kind: DiagramStepKind?, label: String) {
        guard text.hasPrefix("["),
              let close = text.firstIndex(of: "]") else {
            return (nil, text)
        }
        let tag = String(text[text.index(after: text.startIndex) ..< close])
        let rest = String(text[text.index(after: close)...]).trimmingCharacters(in: .whitespacesAndNewlines)
        guard let kind = DiagramStepKind.parse(tag: tag), !rest.isEmpty else {
            return (nil, text)
        }
        return (kind, rest)
    }

    private static func capEdge(_ text: String) -> String {
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleaned.count > maxEdgeLength else { return cleaned }
        return String(cleaned.prefix(maxEdgeLength - 1)) + "…"
    }

    private static func capLabel(_ text: String) -> String {
        let cleaned = text.trimmingCharacters(in: CharacterSet(charactersIn: " .,;:"))
        guard cleaned.count > maxLabelLength else { return cleaned }
        return String(cleaned.prefix(maxLabelLength - 1)) + "…"
    }

    private static func shortLabel(_ text: String) -> String {
        capLabel(text.split(separator: " ").prefix(4).joined(separator: " "))
    }

    // MARK: - Writing it out

    /// The plain-text version that goes into the document.
    func formatted() -> String {
        var lines = ["What it's about", about, "", "How they did it"]
        lines += how.isEmpty ? [Self.notStated] : how.enumerated().map { "\($0.offset + 1). \($0.element)" }
        lines += ["", "What they found"]
        lines += results.isEmpty ? [Self.notStated] : results.map { "- " + $0 }
        if diagram.count >= 2 {
            lines += ["", "In a picture", diagramText]
        }
        return lines.joined(separator: "\n")
    }

    /// A text diagram that survives any font: one line when it fits, otherwise stacked with arrows.
    var diagramText: String {
        let hasEdges = diagramEdges.contains { !$0.isEmpty }
        guard !hasEdges else {
            return zipDiagram(separator: "  ", arrow: { edge in edge.isEmpty ? "→" : "—[\(edge)]→" })
        }
        let oneLine = diagram.joined(separator: "  →  ")
        return oneLine.count <= Self.oneLineLimit ? oneLine : diagram.joined(separator: "\n↓\n")
    }

    private func zipDiagram(separator: String, arrow: (String) -> String) -> String {
        var parts: [String] = []
        for (index, step) in diagram.enumerated() {
            parts.append(step)
            if index < diagram.count - 1 {
                let edge = index < diagramEdges.count ? diagramEdges[index] : ""
                parts.append(arrow(edge))
            }
        }
        return parts.joined(separator: separator)
    }
}
