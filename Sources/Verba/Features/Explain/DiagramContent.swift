import Foundation

struct DiagramStep: Equatable {
    let name: String
    /// One short line saying what happens in this step.
    let caption: String
    /// An SF Symbol name picked from the step's words.
    let icon: String
    /// Semantic role used for shape/color coding and Mermaid export.
    var kind: DiagramStepKind = .process
    /// Optional label on the outgoing arrow to the next step.
    var edgeLabel = ""
}

/// Everything the whiteboard draws: what it is, how it works step by step, and what came out of it.
struct DiagramContent: Equatable {
    let title: String
    let summary: String
    let steps: [DiagramStep]
    /// The most important result. May be empty.
    let headline: String
    /// Supporting results, shown with check marks. May be empty.
    let findings: [String]

    var hasResult: Bool {
        !headline.isEmpty || !findings.isEmpty
    }

    /// Returns nil when there are fewer than two steps, since a single box isn't a diagram.
    init?(lesson: ArticleLesson, fallbackTitle: String) {
        guard lesson.diagram.count >= 2 else { return nil }

        let cleanedTitle = Self.cleanTitle(fallbackTitle)
        title = lesson.title.isEmpty ? (cleanedTitle.isEmpty ? "How it works" : cleanedTitle) : lesson.title
        summary = Self.shorten(Self.firstSentence(of: lesson.about), to: 120)

        steps = lesson.diagram.enumerated().map { index, name in
            let how = index < lesson.how.count ? lesson.how[index] : ""
            let caption = Self.shorten(Self.firstSentence(of: how), to: 70)
            let kind = index < lesson.diagramKinds.count
                ? lesson.diagramKinds[index]
                : DiagramStepKind.infer(from: "\(name) \(caption)")
            let edgeLabel = index < lesson.diagramEdges.count ? lesson.diagramEdges[index] : ""
            return DiagramStep(
                name: name,
                caption: caption,
                icon: DiagramIcon.symbol(for: "\(name) \(caption)"),
                kind: kind,
                edgeLabel: edgeLabel
            )
        }

        let results = lesson.results.map { Self.shorten($0, to: 64) }
        if lesson.headline.isEmpty {
            headline = results.first ?? ""
            findings = Array(results.dropFirst().prefix(3))
        } else {
            headline = Self.shorten(lesson.headline, to: 56)
            findings = Array(results.prefix(3))
        }
    }

    // MARK: - Text helpers

    /// Drops a site name like " | Example" from a page title.
    static func cleanTitle(_ title: String) -> String {
        var result = title
        for separator in [" | ", " - ", " – ", " — "] {
            if let range = result.range(of: separator) {
                result = String(result[..<range.lowerBound])
            }
        }
        return shorten(result.trimmingCharacters(in: .whitespacesAndNewlines), to: 50)
    }

    static func firstSentence(of text: String) -> String {
        let ending = CharacterSet(charactersIn: ". ")
        guard let range = text.range(of: ". ") else { return text.trimmingCharacters(in: ending) }
        return String(text[..<range.lowerBound])
    }

    /// Cuts at a word boundary and adds an ellipsis when the text is too long.
    static func shorten(_ text: String, to limit: Int) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > limit else { return trimmed }

        let cut = String(trimmed.prefix(limit))
        let atWord = cut.lastIndex(of: " ").map { String(cut[..<$0]) } ?? cut
        return atWord.trimmingCharacters(in: CharacterSet(charactersIn: " ,;:.")) + "…"
    }

    /// Exports the diagram as a Mermaid flowchart developers can paste into PRs, docs, or Notion.
    var mermaid: String {
        let direction = steps.count <= 4 ? "LR" : "TD"
        var lines = ["flowchart \(direction)"]
        for (index, step) in steps.enumerated() {
            lines.append("    \(mermaidNode(id: "S\(index + 1)", step: step))")
        }
        for index in 0 ..< max(steps.count - 1, 0) {
            let edge = sanitizeMermaid(steps[index].edgeLabel)
            let connector = edge.isEmpty ? "-->" : "-->|\"\(edge)\"|"
            lines.append("    S\(index + 1) \(connector) S\(index + 2)")
        }
        if !headline.isEmpty {
            let cleanResult = sanitizeMermaid(headline)
            lines.append("    Result([\"\(cleanResult)\"])")
            lines.append("    S\(steps.count) --> Result")
        }
        return lines.joined(separator: "\n")
    }

    private func mermaidNode(id: String, step: DiagramStep) -> String {
        let label = sanitizeMermaid(step.name)
        return switch step.kind {
        case .trigger: "\(id)([\"\(label)\"])"
        case .storage: "\(id)[(\"\(label)\")]"
        case .decision: "\(id){\"\(label)\"}"
        case .output: "\(id)[[\"\(label)\"]]"
        case .process, .network: "\(id)[\"\(label)\"]"
        }
    }

    private func sanitizeMermaid(_ text: String) -> String {
        text.replacingOccurrences(of: "\"", with: "'")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Picks a simple picture for a step from the words in it.
enum DiagramIcon {
    private static let fallback = "lightbulb"

    private static let table: [(words: [String], symbol: String)] = [
        // Specific developer & systems symbols first so compound words match accurately.
        (["database", "sql", "postgres", "sqlite", "redis", "cache", "table", "store"], "cylinder.split.1x2"),
        (["api", "endpoint", "http", "rest", "graphql", "webhook", "rpc", "gateway"], "arrow.left.arrow.right"),
        (["queue", "kafka", "stream", "event", "pubsub", "broker", "worker"], "tray.full"),
        (["auth", "token", "jwt", "oauth", "key", "secret", "credential"], "key"),
        (["git", "branch", "merge", "commit", "diff", "pull request"], "arrow.triangle.branch"),
        (["deploy", "container", "docker", "kubernetes", "pod", "cluster"], "shippingbox"),
        (["cli", "terminal", "shell", "command", "script", "compile"], "terminal"),
        (["error", "fail", "retry", "timeout", "fallback", "exception"], "exclamationmark.triangle"),
        (["check", "assert", "guard", "lint", "verify", "policy"], "checkmark.shield"),
        (["ui", "view", "screen", "window", "render", "browser", "dom"], "macwindow"),
        (["prompt", "llm", "embed", "vector"], "sparkles"),
        (["collect", "data", "record", "survey", "gather", "sample"], "externaldrive"),
        (["train", "learn", "model", "neural", "algorithm", "brain"], "brain.head.profile"),
        (["test", "measure", "evaluate", "compare", "validate"], "chart.bar"),
        (["scan", "image", "photo", "camera", "picture"], "photo"),
        (["patient", "people", "participant", "user", "volunteer", "team"], "person.2"),
        (["search", "find", "detect", "spot", "analy"], "magnifyingglass"),
        (["write", "paper", "document", "report", "publish"], "doc.text"),
        (["compute", "simulat", "program", "code", "software", "run"], "desktopcomputer"),
        (["network", "connect", "send", "internet", "packet", "route"], "network"),
        (["cloud", "server", "storage"], "cloud"),
        (["lock", "secure", "encrypt", "privacy", "password"], "lock"),
        (["money", "cost", "price", "pay", "fund"], "dollarsign.circle"),
        (["time", "wait", "delay", "schedule", "year"], "clock"),
        (["energy", "power", "battery", "electric"], "bolt"),
        (["plant", "grow", "climate", "environment", "tree"], "leaf"),
        (["build", "design", "make", "create", "construct", "engineer"], "wrench.and.screwdriver"),
        (["result", "success", "approve", "confirm"], "checkmark.seal"),
    ]

    static func symbol(for text: String) -> String {
        let lowered = text.lowercased()
        return table.first { entry in entry.words.contains { lowered.contains($0) } }?.symbol ?? fallback
    }
}
