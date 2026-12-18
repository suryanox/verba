import Foundation
import Testing
@testable import Verba

@MainActor
private final class ServiceDiscussAssistant: WritingAssistant {
    private(set) var calls: [(action: WritingAction, text: String)] = []
    var planReply = "SEARCH: Apollo 11 landing"
    var discussReply = "Apollo 11 landed on the Moon on July 20, 1969."

    func transform(_ text: String, using action: WritingAction) async throws -> String {
        calls.append((action, text))
        switch action {
        case .planResearch:
            return planReply
        case .discuss:
            return discussReply
        default:
            return text
        }
    }
}

private struct ServiceArticleFetcher: ArticleFetching {
    func html(from _: URL) async throws -> String {
        throw ArticleError.unreadable
    }
}

private actor ServiceResearchFetcher: ResearchFetching {
    private(set) var queries: [String] = []
    var snippets: [ResearchSnippet]

    init(snippets: [ResearchSnippet] = []) {
        self.snippets = snippets
    }

    func search(query: String) async throws -> [ResearchSnippet] {
        queries.append(query)
        return snippets
    }
}

// MARK: - Prompts and parsing

@Test("Discuss prompt enforces all 7 C's of English and research-first behavior")
func discussPromptIncludesSevenCs() {
    let prompt = WritingPromptBuilder().prompt(for: .discuss, text: "Current Spoken Message:\nWhy is the sky blue?")

    for principle in ["Clear", "Concise", "Concrete", "Correct", "Coherent", "Complete", "Courteous"] {
        #expect(prompt.contains(principle))
    }
    #expect(prompt.contains("Research Notes"))
    #expect(prompt.contains("spoken by voice"))
    #expect(prompt.contains("Why is the sky blue?"))
}

@Test("The Discuss prompt says the research may be off-topic, and the planner is told the query is public")
func promptsGuardAgainstBadResearchAndLeaks() {
    let builder = WritingPromptBuilder()
    let discuss = builder.prompt(for: .discuss, text: "Question")
    let plan = builder.prompt(for: .planResearch, text: "Question")

    #expect(discuss.contains("incomplete or off-topic"))
    #expect(discuss.contains("unverified"))
    #expect(plan.contains("public search engine"))
    #expect(plan.contains("anything from the user's own writing"))
}

@Test("Research planner parses SEARCH and NONE")
func researchQueryParsing() {
    let quoted = DiscussResearcher.parseSearchQuery(
        from: "SEARCH: \"Swift 6 concurrency\"",
        fallbackMessage: "x"
    )
    #expect(quoted == "Swift 6 concurrency")
    #expect(DiscussResearcher.parseSearchQuery(from: "NONE", fallbackMessage: "Make that shorter") == nil)
    #expect(DiscussResearcher.parseSearchQuery(from: "NONE - conversational", fallbackMessage: "Thanks") == nil)
}

@Test("If the planner ignores the format, only topic words are searched, never the whole sentence")
func fallbackSearchesOnlyKeywords() {
    let fallback = DiscussResearcher.parseSearchQuery(
        from: "I would love to search that",
        fallbackMessage: "Tell me about the history of Rome please"
    )
    #expect(fallback == "history rome")

    #expect(DiscussResearcher.keywords(from: "Tell me about Mars please") == "mars")
    #expect(
        DiscussResearcher.keywords(from: "How does the Rust borrow checker work, and why does Rust use it?")
            == "rust borrow checker work use"
    )
    #expect(DiscussResearcher.keywords(from: "um uh the and") == nil)
}

// MARK: - The service

@Test("DiscussService researches before answering and passes history, research, and spoken message")
@MainActor
func serviceResearchesBeforeAnswering() async throws {
    let sourceURL = try #require(URL(string: "https://en.wikipedia.org/wiki/Apollo_11"))
    let assistant = ServiceDiscussAssistant()
    let research = ServiceResearchFetcher(snippets: [
        ResearchSnippet(
            title: "Apollo 11",
            url: sourceURL,
            summary: "First crewed mission to land on the Moon in 1969."
        ),
    ])
    let service = DiscussService(
        assistant: assistant,
        articleFetcher: ServiceArticleFetcher(),
        researchFetcher: research
    )
    let history = [
        DiscussionTurn(role: .user, text: "Let's talk about NASA."),
        DiscussionTurn(role: .assistant, text: "Sure. Which NASA mission or topic would you like to explore?"),
    ]

    let reply = try await service.respond(
        to: "When did Apollo 11 land?",
        history: history,
        draftText: nil
    )

    #expect(assistant.calls.map(\.action) == [.planResearch, .discuss])
    #expect(await research.queries == ["Apollo 11 landing"])

    let discussInput = try #require(assistant.calls.last?.text)
    #expect(discussInput.contains("Let's talk about NASA."))
    #expect(discussInput.contains("Which NASA mission or topic would you like to explore?"))
    #expect(discussInput.contains("First crewed mission to land on the Moon in 1969."))
    #expect(discussInput.contains("When did Apollo 11 land?"))
    #expect(reply.text == assistant.discussReply)
    #expect(reply.sources == [ResearchSource(title: "Apollo 11", url: sourceURL)])
    #expect(reply.note == nil)
}

@Test("DiscussService skips web search when planner returns NONE")
@MainActor
func serviceSkipsSearchOnNone() async throws {
    let assistant = ServiceDiscussAssistant()
    assistant.planReply = "NONE"
    let research = ServiceResearchFetcher()
    let service = DiscussService(
        assistant: assistant,
        articleFetcher: ServiceArticleFetcher(),
        researchFetcher: research
    )

    let reply = try await service.respond(
        to: "Can you say that more simply?",
        history: [DiscussionTurn(role: .assistant, text: "Rayleigh scattering favors short wavelengths.")],
        draftText: nil
    )

    #expect(await research.queries.isEmpty)
    #expect(reply.note == nil)
}

@Test("A search that finds nothing is flagged on the reply instead of looking researched")
@MainActor
func emptySearchIsFlagged() async throws {
    let assistant = ServiceDiscussAssistant()
    let service = DiscussService(
        assistant: assistant,
        articleFetcher: ServiceArticleFetcher(),
        researchFetcher: ServiceResearchFetcher(snippets: [])
    )

    let reply = try await service.respond(to: "When did Apollo 11 land?", history: [], draftText: nil)

    #expect(reply.sources.isEmpty)
    #expect(reply.note?.contains("No web sources found") == true)
    #expect(reply.note?.contains("Apollo 11 landing") == true)
}

@Test("With web research off, the planner and the search are skipped and the reply says so")
@MainActor
func webResearchOffStaysOffline() async throws {
    let assistant = ServiceDiscussAssistant()
    let research = ServiceResearchFetcher()
    let service = DiscussService(
        assistant: assistant,
        articleFetcher: ServiceArticleFetcher(),
        researchFetcher: research
    )

    let reply = try await service.respond(
        to: "When did Apollo 11 land?",
        history: [],
        draftText: nil,
        webResearch: false
    )

    #expect(assistant.calls.map(\.action) == [.discuss])
    #expect(await research.queries.isEmpty)
    #expect(reply.note?.contains("Web research is off") == true)
}

@Test("A reply's honesty note and sources survive being saved and loaded")
func turnWithNoteRoundTrips() throws {
    let url = try #require(URL(string: "https://example.com/a"))
    let turn = DiscussionTurn(
        role: .assistant,
        text: "Answer",
        sources: [ResearchSource(title: "A", url: url)],
        note: "No web sources found."
    )

    let decoded = try JSONDecoder().decode(DiscussionTurn.self, from: JSONEncoder().encode(turn))

    #expect(decoded == turn)
    #expect(decoded.note == "No web sources found.")
}

@Test("DiscussContextFormatter trims oldest turns when exceeding history budget")
func contextFormatterTrimsOldestTurns() {
    let turns = (1 ... 6).map { index in
        DiscussionTurn(
            role: index.isMultiple(of: 2) ? .assistant : .user,
            text: "Turn \(index): " + String(repeating: "word ", count: 40)
        )
    }

    let formatted = DiscussContextFormatter.discussInput(
        message: "Latest question",
        history: turns,
        research: ResearchBrief(query: nil, snippets: []),
        draftText: nil,
        budget: DiscussContextFormatter.Budget(historyCharacters: 550, researchCharacters: 200, draftCharacters: 200)
    )

    #expect(formatted.contains("[Earlier turns omitted for length]"))
    #expect(formatted.contains("Turn 6:"))
    #expect(!formatted.contains("Turn 1:"))
    #expect(formatted.contains("Latest question"))
}
