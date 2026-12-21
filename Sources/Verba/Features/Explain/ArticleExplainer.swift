import Foundation

struct ArticleExplanation: Equatable {
    let title: String
    let url: URL

    let text: String

    let lesson: ArticleLesson?

    var formatted: String {
        let heading = title.isEmpty ? (url.host ?? url.absoluteString) : title
        return "\(heading)\n\(url.absoluteString)\n\n\(lesson?.formatted() ?? text)"
    }

}

enum ArticleURL {

    static func parse(_ input: String) -> URL? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains(where: \.isWhitespace) else { return nil }

        let candidate = trimmed.contains("://") ? trimmed : "https://" + trimmed
        guard let url = URL(string: candidate),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host,
              host.contains(".") else { return nil }
        return url
    }
}

enum ArticleChunker {
    static func chunks(from text: String, maxCharacters: Int) -> [String] {
        var chunks: [String] = []
        var current = ""

        for paragraph in text.components(separatedBy: "\n\n") {
            for piece in pieces(of: paragraph, maxCharacters: maxCharacters) {
                if !current.isEmpty, current.count + piece.count + 2 > maxCharacters {
                    chunks.append(current)
                    current = ""
                }
                current += current.isEmpty ? piece : "\n\n" + piece
            }
        }
        if !current.isEmpty { chunks.append(current) }
        return chunks
    }

    private static func pieces(of paragraph: String, maxCharacters: Int) -> [String] {
        guard !paragraph.isEmpty else { return [] }
        var pieces: [String] = []
        var remaining = Substring(paragraph)

        while remaining.count > maxCharacters {
            let cut = remaining.index(remaining.startIndex, offsetBy: maxCharacters)
            pieces.append(String(remaining[..<cut]))
            remaining = remaining[cut...]
        }
        pieces.append(String(remaining))
        return pieces
    }
}

@MainActor
struct ArticleExplainer {
    static let chunkCharacters = 5_000
    static let maxChunks = 8
    // Keep room for the teaching prompt so the complete model input stays below the 8K-character limit.
    static let materialCharacters = 6_000
    static let minimumCharacters = 400

    let fetcher: any ArticleFetching
    let assistant: any WritingAssistant

    func explain(_ url: URL, progress: (String) -> Void = { _ in }) async throws -> ArticleExplanation {
        progress("Reading the page…")
        let html = try await fetcher.html(from: url)
        let article = ArticleExtractor().extract(from: html)
        guard article.text.count >= Self.minimumCharacters else { throw ArticleError.unreadable }

        let material = try await material(from: article.text, progress: progress)
        progress("Writing the explanation…")

        let reply = try await assistant.transform("Title: \(article.title)\n\n\(material)", using: .explainArticle)
        let text = reply.trimmingCharacters(in: .whitespacesAndNewlines)
        return ArticleExplanation(title: article.title, url: url, text: text, lesson: ArticleLesson.parse(text))
    }

    private func material(from text: String, progress: (String) -> Void) async throws -> String {
        let chunks = ArticleChunker.chunks(from: text, maxCharacters: Self.chunkCharacters)
        guard chunks.count > 1 else { return text }

        let used = chunks.prefix(Self.maxChunks)
        var notes: [String] = []
        for (index, chunk) in used.enumerated() {
            progress("Understanding part \(index + 1) of \(used.count)…")
            notes.append(try await assistant.transform(chunk, using: .condenseNotes))
        }
        return compactNotes(notes, maxCharacters: Self.materialCharacters)
    }

    private func compactNotes(_ notes: [String], maxCharacters: Int) -> String {
        let lines = notes.map { note in
            note.components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
        }
        var selected: [String] = []
        var lineIndex = 0

        while selected.joined(separator: "\n").count < maxCharacters {
            var addedLine = false
            for noteLines in lines where lineIndex < noteLines.count {
                let candidate = noteLines[lineIndex]
                let proposed = selected.isEmpty
                    ? candidate
                    : selected.joined(separator: "\n") + "\n" + candidate
                guard proposed.count <= maxCharacters else { return proposed == candidate ? "" : selected.joined(separator: "\n") }
                selected.append(candidate)
                addedLine = true
            }
            guard addedLine else { break }
            lineIndex += 1
        }
        return selected.joined(separator: "\n")
    }
}
