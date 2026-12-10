import Foundation
import Testing
@testable import Verba

@MainActor
private final class QueueSpeech: LiveSpeechSession {
    var transcripts: [String]

    init(transcripts: [String]) {
        self.transcripts = transcripts
    }

    func start() async throws -> AsyncStream<String> {
        let next = transcripts.isEmpty ? "" : transcripts.removeFirst()
        return AsyncStream { continuation in
            if !next.isEmpty {
                continuation.yield(next)
            }
            continuation.finish()
        }
    }

    func stop() {}
}

@MainActor
private final class RecordingDiscussAssistant: WritingAssistant {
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

/// Fails to answer until told otherwise, to test that a spoken question is never lost.
@MainActor
private final class FlakyAssistant: WritingAssistant {
    var shouldFail = true
    private(set) var discussInputs: [String] = []

    func transform(_ text: String, using action: WritingAction) async throws -> String {
        switch action {
        case .planResearch:
            return "NONE"
        case .discuss:
            discussInputs.append(text)
            if shouldFail { throw ArticleError.unreadable }
            return "Here is the answer."
        default:
            return text
        }
    }
}

@MainActor
private struct DiagramStub: WritingAssistant {
    let reply: String

    func transform(_ text: String, using action: WritingAction) async throws -> String {
        action == .makeDiagram ? reply : text
    }
}

private struct StubArticleFetcher: ArticleFetching {
    var htmlByURL: [URL: String] = [:]

    func html(from url: URL) async throws -> String {
        if let html = htmlByURL[url] {
            return html
        }
        throw ArticleError.unreadable
    }
}

private actor StubResearchFetcher: ResearchFetching {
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

@MainActor
private func makeDefaults() throws -> UserDefaults {
    let suiteName = "verba.tests.discuss.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suiteName))
    defaults.removePersistentDomain(forName: suiteName)
    return defaults
}

@MainActor
private func makeModel(
    speech: LiveSpeechSession,
    assistant: WritingAssistant,
    research: any ResearchFetching = StubResearchFetcher(),
    defaults: UserDefaults
) -> ComposerViewModel {
    ComposerViewModel(
        liveSpeech: speech,
        writingAssistant: assistant,
        articleFetcher: StubArticleFetcher(),
        researchFetcher: research,
        defaults: defaults
    )
}

@MainActor
private func waitUntilIdle(_ model: ComposerViewModel) async {
    for _ in 0 ..< 200 where model.isBusy {
        try? await Task.sleep(for: .milliseconds(10))
    }
}

@MainActor
private func dictateTurn(in model: ComposerViewModel) async {
    model.startRecording()
    for _ in 0 ..< 100 where model.discussDraftText.isEmpty {
        try? await Task.sleep(for: .milliseconds(10))
    }
    model.stopRecording()
    await waitUntilIdle(model)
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
    let assistant = RecordingDiscussAssistant()
    let research = StubResearchFetcher(snippets: [
        ResearchSnippet(
            title: "Apollo 11",
            url: sourceURL,
            summary: "First crewed mission to land on the Moon in 1969."
        ),
    ])
    let service = DiscussService(
        assistant: assistant,
        articleFetcher: StubArticleFetcher(),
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
    let assistant = RecordingDiscussAssistant()
    assistant.planReply = "NONE"
    let research = StubResearchFetcher()
    let service = DiscussService(
        assistant: assistant,
        articleFetcher: StubArticleFetcher(),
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
    let assistant = RecordingDiscussAssistant()
    let service = DiscussService(
        assistant: assistant,
        articleFetcher: StubArticleFetcher(),
        researchFetcher: StubResearchFetcher(snippets: [])
    )

    let reply = try await service.respond(to: "When did Apollo 11 land?", history: [], draftText: nil)

    #expect(reply.sources.isEmpty)
    #expect(reply.note?.contains("No web sources found") == true)
    #expect(reply.note?.contains("Apollo 11 landing") == true)
}

@Test("With web research off, the planner and the search are skipped and the reply says so")
@MainActor
func webResearchOffStaysOffline() async throws {
    let assistant = RecordingDiscussAssistant()
    let research = StubResearchFetcher()
    let service = DiscussService(
        assistant: assistant,
        articleFetcher: StubArticleFetcher(),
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

// MARK: - In the app

@Test("Discuss mode keeps voice input out of the draft, stays in Discuss mode, and sends history on follow-up")
@MainActor
func discussModeMultiTurnVoiceFlow() async throws {
    let sourceURL = try #require(URL(string: "https://en.wikipedia.org/wiki/Apollo_11"))
    let assistant = RecordingDiscussAssistant()
    let research = StubResearchFetcher(snippets: [
        ResearchSnippet(title: "Apollo 11", url: sourceURL, summary: "Neil Armstrong stepped onto the Moon first."),
    ])
    let model = makeModel(
        speech: QueueSpeech(transcripts: ["When did Apollo 11 land?", "Who walked on the Moon first?"]),
        assistant: assistant,
        research: research,
        defaults: try makeDefaults()
    )
    model.text = "My essay draft"
    model.mode = .discuss

    await dictateTurn(in: model)
    #expect(model.mode == .discuss)
    #expect(model.text == "My essay draft")
    #expect(model.discussion.map(\.text) == ["When did Apollo 11 land?", assistant.discussReply])

    assistant.discussReply = "Neil Armstrong stepped onto the lunar surface first."
    await dictateTurn(in: model)
    #expect(model.mode == .discuss)
    #expect(model.discussion.count == 4)

    let secondPrompt = try #require(assistant.calls.last(where: { $0.action == .discuss })?.text)
    #expect(secondPrompt.contains("When did Apollo 11 land?"))
    #expect(secondPrompt.contains("Apollo 11 landed on the Moon on July 20, 1969."))
    #expect(secondPrompt.contains("Who walked on the Moon first?"))
}

@Test("A spoken question stays in the thread when the answer fails, and can be retried without repeating it")
@MainActor
func failedQuestionCanBeRetried() async throws {
    let assistant = FlakyAssistant()
    let model = makeModel(
        speech: QueueSpeech(transcripts: ["Why is the sky blue?"]),
        assistant: assistant,
        defaults: try makeDefaults()
    )
    model.mode = .discuss

    await dictateTurn(in: model)

    #expect(model.discussion.map(\.text) == ["Why is the sky blue?"])
    #expect(model.canRetryDiscussion)
    guard case .error = model.phase else {
        Issue.record("Expected an error after the failed answer")
        return
    }

    assistant.shouldFail = false
    model.retryDiscussion()
    await waitUntilIdle(model)

    #expect(model.discussion.map(\.role) == [.user, .assistant])
    #expect(model.discussion.map(\.text) == ["Why is the sky blue?", "Here is the answer."])
    #expect(!model.canRetryDiscussion)

    let retryInput = try #require(assistant.discussInputs.last)
    #expect(retryInput.components(separatedBy: "Why is the sky blue?").count - 1 == 1)
}

@Test("Web research is on by default, can be turned off, and the choice is remembered")
@MainActor
func webResearchSettingPersists() throws {
    let defaults = try makeDefaults()
    let first = makeModel(speech: QueueSpeech(transcripts: []), assistant: FlakyAssistant(), defaults: defaults)
    #expect(first.webResearchEnabled)

    first.webResearchEnabled = false

    let second = makeModel(speech: QueueSpeech(transcripts: []), assistant: FlakyAssistant(), defaults: defaults)
    #expect(!second.webResearchEnabled)
}

@Test("Discussion history survives relaunch and can be cleared")
@MainActor
func discussionSurvivesRelaunchAndClears() async throws {
    let speech = QueueSpeech(transcripts: ["When did Apollo 11 land?"])
    let assistant = RecordingDiscussAssistant()
    let defaults = try makeDefaults()

    let first = makeModel(speech: speech, assistant: assistant, defaults: defaults)
    first.mode = .discuss
    await dictateTurn(in: first)
    #expect(first.discussion.count == 2)

    let relaunched = makeModel(speech: speech, assistant: assistant, defaults: defaults)
    #expect(relaunched.discussion.count == 2)

    relaunched.clearDiscussion()
    #expect(relaunched.discussion.isEmpty)
}

@Test("Draft context is opt-in in Discuss mode, and it never reaches the search planner")
@MainActor
func draftContextIsOptInAndNeverPlanned() async throws {
    let assistant = RecordingDiscussAssistant()
    assistant.planReply = "NONE"
    let model = makeModel(
        speech: QueueSpeech(transcripts: ["How can I tighten my opening?"]),
        assistant: assistant,
        defaults: try makeDefaults()
    )
    model.text = "Secret draft paragraph"
    model.mode = .discuss
    model.includeDraftInDiscussion = true

    await dictateTurn(in: model)

    let discussInput = try #require(assistant.calls.last(where: { $0.action == .discuss })?.text)
    #expect(discussInput.contains("Secret draft paragraph"))

    let planInput = try #require(assistant.calls.first(where: { $0.action == .planResearch })?.text)
    #expect(!planInput.contains("Secret draft paragraph"))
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

@Test("ComposerViewModel visualize generates a diagram from any text or discussion reply")
@MainActor
func visualizeBuildsDiagramFromText() async throws {
    let structured = """
    Title: Auth Flow
    About: Verifies JWT tokens before serving data.
    How:
    - Client sends bearer token.
    - Gateway validates signature.
    Results:
    - Unauthorized requests are blocked.
    Headline: Blocks invalid tokens
    Diagram: [Trigger] Client -[Bearer]-> [Decision] Valid JWT? -[yes]-> [Output] Serve JSON
    """
    let model = makeModel(
        speech: QueueSpeech(transcripts: []),
        assistant: DiagramStub(reply: structured),
        defaults: try makeDefaults()
    )

    model.visualize("Client sends bearer token to gateway", fallbackTitle: "Auth")
    await waitUntilIdle(model)

    let diagram = try #require(model.diagram)
    #expect(diagram.title == "Auth Flow")
    #expect(diagram.steps.map(\.name) == ["Client", "Valid JWT?", "Serve JSON"])
    #expect(diagram.mermaid.contains("S1 -->|\"Bearer\"| S2"))
}
