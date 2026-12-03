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
private func waitUntilIdle(_ model: ComposerViewModel) async {
    for _ in 0 ..< 200 where model.isBusy {
        try? await Task.sleep(for: .milliseconds(10))
    }
}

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

@Test("Research planner parses SEARCH, NONE, and fallback queries")
func researchQueryParsing() {
    let quoted = DiscussResearcher.parseSearchQuery(
        from: "SEARCH: \"Swift 6 concurrency\"",
        fallbackMessage: "x"
    )
    #expect(quoted == "Swift 6 concurrency")
    #expect(DiscussResearcher.parseSearchQuery(from: "NONE", fallbackMessage: "Make that shorter") == nil)
    #expect(DiscussResearcher.parseSearchQuery(from: "NONE - conversational", fallbackMessage: "Thanks") == nil)
    let fallback = DiscussResearcher.parseSearchQuery(
        from: "UNEXPECTED ECHO",
        fallbackMessage: "Tell me about Mars"
    )
    #expect(fallback == "Tell me about Mars")
}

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

    _ = try await service.respond(
        to: "Can you say that more simply?",
        history: [DiscussionTurn(role: .assistant, text: "Rayleigh scattering favors short wavelengths.")],
        draftText: nil
    )

    #expect(await research.queries.isEmpty)
}

@Test("Discuss mode keeps voice input out of the draft, stays in Discuss mode, and sends history on follow-up")
@MainActor
func discussModeMultiTurnVoiceFlow() async throws {
    let sourceURL = try #require(URL(string: "https://en.wikipedia.org/wiki/Apollo_11"))
    let speech = QueueSpeech(transcripts: ["When did Apollo 11 land?", "Who walked on the Moon first?"])
    let assistant = RecordingDiscussAssistant()
    let research = StubResearchFetcher(snippets: [
        ResearchSnippet(title: "Apollo 11", url: sourceURL, summary: "Neil Armstrong stepped onto the Moon first."),
    ])
    let model = ComposerViewModel(
        liveSpeech: speech,
        writingAssistant: assistant,
        articleFetcher: StubArticleFetcher(),
        researchFetcher: research,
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

@Test("Discussion history survives relaunch and can be cleared")
@MainActor
func discussionSurvivesRelaunchAndClears() async throws {
    let speech = QueueSpeech(transcripts: ["When did Apollo 11 land?"])
    let assistant = RecordingDiscussAssistant()
    let defaults = try makeDefaults()

    let first = ComposerViewModel(
        liveSpeech: speech,
        writingAssistant: assistant,
        articleFetcher: StubArticleFetcher(),
        researchFetcher: StubResearchFetcher(),
        defaults: defaults
    )
    first.mode = .discuss
    await dictateTurn(in: first)
    #expect(first.discussion.count == 2)

    let relaunched = ComposerViewModel(
        liveSpeech: speech,
        writingAssistant: assistant,
        articleFetcher: StubArticleFetcher(),
        researchFetcher: StubResearchFetcher(),
        defaults: defaults
    )
    #expect(relaunched.discussion.count == 2)

    relaunched.clearDiscussion()
    #expect(relaunched.discussion.isEmpty)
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

@Test("Draft context is only sent in Discuss mode when includeDraftInDiscussion is enabled")
@MainActor
func draftContextIsOptIn() async throws {
    let speech = QueueSpeech(transcripts: ["How can I tighten my opening?"])
    let assistant = RecordingDiscussAssistant()
    assistant.planReply = "NONE"

    let model = ComposerViewModel(
        liveSpeech: speech,
        writingAssistant: assistant,
        articleFetcher: StubArticleFetcher(),
        researchFetcher: StubResearchFetcher(),
        defaults: try makeDefaults()
    )
    model.text = "Secret draft paragraph"
    model.mode = .discuss
    model.includeDraftInDiscussion = true

    model.startRecording()
    for _ in 0 ..< 100 where model.discussDraftText.isEmpty {
        try? await Task.sleep(for: .milliseconds(10))
    }
    model.stopRecording()
    await waitUntilIdle(model)

    let discussInput = try #require(assistant.calls.last(where: { $0.action == .discuss })?.text)
    #expect(discussInput.contains("Secret draft paragraph"))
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
