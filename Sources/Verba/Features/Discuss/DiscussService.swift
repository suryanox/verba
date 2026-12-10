import Foundation
#if canImport(FoundationModels)
    import FoundationModels
#endif

struct DiscussReply: Equatable, Sendable {
    let text: String
    let sources: [ResearchSource]
    /// Set when the answer wasn't backed by web sources, so the reader knows how much to trust it.
    let note: String?
}

/// Formats conversation history, research findings, optional draft text, and the new voice message
/// within the on-device model's context budget.
enum DiscussContextFormatter {
    struct Budget {
        let historyCharacters: Int
        let researchCharacters: Int
        let draftCharacters: Int

        static let standard = Budget(
            historyCharacters: 4_000,
            researchCharacters: 2_200,
            draftCharacters: 1_500
        )

        static let compact = Budget(
            historyCharacters: 1_400,
            researchCharacters: 900,
            draftCharacters: 600
        )
    }

    /// Only the conversation and the latest message go to the search planner. The person's own draft never does,
    /// because the planner's output becomes a search query that leaves this Mac.
    static func planningInput(message: String, history: [DiscussionTurn]) -> String {
        var sections: [String] = []
        let recent = formatHistory(history, maxCharacters: 1_200)
        if !recent.isEmpty {
            sections.append("Recent conversation:\n\(recent)")
        }
        sections.append("Latest message:\n\(message)")
        return sections.joined(separator: "\n\n")
    }

    static func discussInput(
        message: String,
        history: [DiscussionTurn],
        research: ResearchBrief,
        draftText: String?,
        budget: Budget = .standard
    ) -> String {
        var sections: [String] = []

        let formattedHistory = formatHistory(history, maxCharacters: budget.historyCharacters)
        if !formattedHistory.isEmpty {
            sections.append("Conversation History:\n\(formattedHistory)")
        }

        let formattedResearch = formatResearch(research, maxCharacters: budget.researchCharacters)
        if !formattedResearch.isEmpty {
            sections.append("Research Notes:\n\(formattedResearch)")
        }

        if let draft = cleanedDraft(draftText, maxCharacters: budget.draftCharacters) {
            sections.append("Current Document Draft:\n\(draft)")
        }

        sections.append("Current Spoken Message:\n\(message)")
        return sections.joined(separator: "\n\n")
    }

    private static func formatHistory(_ history: [DiscussionTurn], maxCharacters: Int) -> String {
        guard !history.isEmpty, maxCharacters > 0 else { return "" }

        var selected: [String] = []
        var total = 0

        for turn in history.reversed() {
            let speaker = turn.role == .user ? "User" : "Verba"
            let line = "\(speaker): \(turn.text.trimmingCharacters(in: .whitespacesAndNewlines))"
            let cost = line.count + 2
            if !selected.isEmpty, total + cost > maxCharacters {
                break
            }
            if selected.isEmpty, line.count > maxCharacters {
                selected.append(String(line.prefix(maxCharacters)))
                break
            }
            selected.append(line)
            total += cost
        }

        var lines = Array(selected.reversed())
        if lines.count < history.count {
            lines.insert("[Earlier turns omitted for length]", at: 0)
        }
        return lines.joined(separator: "\n\n")
    }

    private static func formatResearch(_ research: ResearchBrief, maxCharacters: Int) -> String {
        guard !research.snippets.isEmpty, maxCharacters > 0 else { return "" }

        var blocks: [String] = []
        var total = 0
        for snippet in research.snippets {
            let block = "- \(snippet.title) (\(snippet.url.absoluteString)): \(snippet.summary)"
            if !blocks.isEmpty, total + block.count + 1 > maxCharacters {
                break
            }
            blocks.append(String(block.prefix(maxCharacters)))
            total += block.count + 1
        }
        return blocks.joined(separator: "\n")
    }

    private static func cleanedDraft(_ draftText: String?, maxCharacters: Int) -> String? {
        guard let draftText else { return nil }
        let trimmed = draftText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, maxCharacters > 0 else { return nil }
        return String(trimmed.prefix(maxCharacters))
    }
}

/// Researches the topic first, then sends conversation history, research notes, and the spoken message
/// to Verba for a concise, 7-C's response.
@MainActor
struct DiscussService {
    let assistant: any WritingAssistant
    let articleFetcher: any ArticleFetching
    let researchFetcher: any ResearchFetching

    init(
        assistant: any WritingAssistant,
        articleFetcher: any ArticleFetching = URLSessionArticleFetcher(),
        researchFetcher: any ResearchFetching = WebResearchFetcher()
    ) {
        self.assistant = assistant
        self.articleFetcher = articleFetcher
        self.researchFetcher = researchFetcher
    }

    func respond(
        to message: String,
        history: [DiscussionTurn],
        draftText: String?,
        webResearch: Bool = true,
        progress: (String) -> Void = { _ in }
    ) async throws -> DiscussReply {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        let brief = try await gatherResearch(
            for: trimmed,
            history: history,
            webResearch: webResearch,
            progress: progress
        )

        progress("Thinking…")
        let replyText = try await generateReply(
            message: trimmed,
            history: history,
            brief: brief,
            draftText: draftText
        )
        return DiscussReply(
            text: replyText,
            sources: brief.sources,
            note: Self.note(for: brief, webResearch: webResearch)
        )
    }

    /// With web research off, nothing leaves this Mac, so the planner and the lookups are skipped entirely.
    private func gatherResearch(
        for message: String,
        history: [DiscussionTurn],
        webResearch: Bool,
        progress: (String) -> Void
    ) async throws -> ResearchBrief {
        guard webResearch else { return ResearchBrief(query: nil, snippets: []) }

        progress("Reviewing context…")
        let researcher = DiscussResearcher(
            assistant: assistant,
            articleFetcher: articleFetcher,
            researchFetcher: researchFetcher
        )
        return try await researcher.research(for: message, history: history, progress: progress)
    }

    private static func note(for brief: ResearchBrief, webResearch: Bool) -> String? {
        guard webResearch else { return "Web research is off, so this comes from general knowledge." }
        guard let query = brief.query, brief.isEmpty else { return nil }
        return "No web sources found for “\(query)”, so this comes from general knowledge."
    }

    private func generateReply(
        message: String,
        history: [DiscussionTurn],
        brief: ResearchBrief,
        draftText: String?
    ) async throws -> String {
        let standardInput = DiscussContextFormatter.discussInput(
            message: message,
            history: history,
            research: brief,
            draftText: draftText,
            budget: .standard
        )
        do {
            let reply = try await assistant.transform(standardInput, using: .discuss)
            return reply.trimmingCharacters(in: .whitespacesAndNewlines)
        } catch {
            guard isContextWindowExceeded(error) else { throw error }
            let compactInput = DiscussContextFormatter.discussInput(
                message: message,
                history: history,
                research: brief,
                draftText: draftText,
                budget: .compact
            )
            let reply = try await assistant.transform(compactInput, using: .discuss)
            return reply.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    private func isContextWindowExceeded(_ error: Error) -> Bool {
        #if canImport(FoundationModels)
            if #available(macOS 26.0, *),
               case LanguageModelSession.GenerationError.exceededContextWindowSize = error {
                return true
            }
        #endif
        return false
    }
}
