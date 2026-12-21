import Foundation

struct ArticleLesson: Equatable {
    let about: String
    let how: [String]
    let results: [String]
    var title = ""
    var headline = ""

    private static let notStated = "Not stated."

    private enum Section: Hashable { case title, about, how, results, headline }

    static func parse(_ text: String) -> ArticleLesson? {
        var sections: [Section: [String]] = [:]
        var current: Section?

        for rawLine in text.components(separatedBy: .newlines) {
            let line = clean(rawLine)
            guard !line.isEmpty else { continue }
            if let found = header(in: line) {
                current = found.section
                if !found.rest.isEmpty { sections[found.section, default: []].append(found.rest) }
            } else if let current {
                sections[current, default: []].append(line)
            }
        }

        let about = (sections[.about] ?? []).joined(separator: " ")
        let how = items(sections[.how] ?? [])
        let results = items(sections[.results] ?? [])
        guard !about.isEmpty, !how.isEmpty || !results.isEmpty else { return nil }
        return ArticleLesson(
            about: about,
            how: how,
            results: results,
            title: oneLine(sections[.title]),
            headline: oneLine(sections[.headline])
        )
    }

    private static func oneLine(_ lines: [String]?) -> String {
        (lines ?? []).joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: ". "))
    }

    private static func header(in line: String) -> (section: Section, rest: String)? {
        let lowered = line.lowercased()
        let labels: [(String, Section)] = [
            ("title", .title), ("about", .about), ("how", .how),
            ("results", .results), ("result", .results), ("headline", .headline)
        ]
        for (label, section) in labels where lowered.hasPrefix(label + ":") {
            return (section, String(line.dropFirst(label.count + 1)).trimmingCharacters(in: .whitespaces))
        }
        return nil
    }

    private static func clean(_ line: String) -> String {
        let plain = line.replacingOccurrences(of: "**", with: "")
        let trimmed = plain.trimmingCharacters(in: .whitespacesAndNewlines)
        return String(trimmed.drop(while: { $0 == "#" || $0 == " " }))
    }

    private static func items(_ lines: [String]) -> [String] {
        lines.map { line in
            var result = line
            if let range = result.range(of: #"^\s*([-•–*]|\d+[.)])\s+"#, options: .regularExpression) {
                result.removeSubrange(range)
            }
            return result.trimmingCharacters(in: .whitespacesAndNewlines)
        }.filter {
            !$0.isEmpty && $0.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ". ")) != "not stated"
        }
    }

    func formatted() -> String {
        var lines = ["What it's about", about, "", "How it works"]
        lines += how.isEmpty ? [Self.notStated] : how.enumerated().map { "\($0.offset + 1). \($0.element)" }
        lines += ["", "What they found"]
        lines += results.isEmpty ? [Self.notStated] : results.map { "- " + $0 }
        return lines.joined(separator: "\n")
    }
}
