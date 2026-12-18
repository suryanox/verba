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

private struct DiscussArticleFetcher: ArticleFetching {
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
    articleFetcher: any ArticleFetching = DiscussArticleFetcher(),
    research: any ResearchFetching = StubResearchFetcher(),
    defaults: UserDefaults
) -> ComposerViewModel {
    ComposerViewModel(
        liveSpeech: speech,
        writingAssistant: assistant,
        articleFetcher: articleFetcher,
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
    #expect(model.diagramRevision == 1)
}

@Test("A failed visualize call preserves the previous diagram, and clear removes it")
@MainActor
func failedVisualizePreservesExistingDiagram() async throws {
    let valid = """
    Title: Cache Flow
    About: Reads cache first.
    How:
    - Check cache.
    - Query DB.
    Results:
    - Faster reads.
    Diagram: Check cache > Query DB
    """
    let assistant = FlakyAssistant()
    let model = makeModel(
        speech: QueueSpeech(transcripts: []),
        assistant: DiagramStub(reply: valid),
        defaults: try makeDefaults()
    )
    model.visualize("Check cache then query DB", fallbackTitle: "Cache")
    await waitUntilIdle(model)
    let initial = try #require(model.diagram)
    let initialRevision = model.diagramRevision

    let failingModel = makeModel(
        speech: QueueSpeech(transcripts: []),
        assistant: assistant,
        defaults: try makeDefaults()
    )
    failingModel.diagram = initial
    failingModel.visualize("Too vague", fallbackTitle: "Vague")
    await waitUntilIdle(failingModel)

    #expect(failingModel.diagram == initial)
    #expect(failingModel.diagramRevision == 0)

    model.text = "Draft"
    model.clear()
    #expect(model.diagram == nil)
    #expect(initialRevision == 1)
}

@Test("In Discuss mode, submitLink reads the link into the conversation history instead of the draft")
@MainActor
func submitLinkInDiscussModeAppendsToConversation() async throws {
    let url = try #require(URL(string: "https://example.com/post"))
    let assistant = RecordingDiscussAssistant()
    let research = StubResearchFetcher()
    let fetcher = DiscussArticleFetcher(htmlByURL: [
        url: "<html><head><title>Example Post</title></head><body><article><p>"
            + "Solar cells convert sunlight into electricity cleanly."
            + "</p></article></body></html>",
    ])
    let model = makeModel(
        speech: QueueSpeech(transcripts: []),
        assistant: assistant,
        articleFetcher: fetcher,
        research: research,
        defaults: try makeDefaults()
    )
    model.text = "Normal draft"
    model.mode = .discuss

    model.submitLink("https://example.com/post")
    await waitUntilIdle(model)

    #expect(model.text == "Normal draft")
    #expect(model.mode == .discuss)
    #expect(model.discussion.map(\.role) == [.user, .assistant])
    #expect(model.discussion.first?.text == "https://example.com/post")
    #expect(model.discussion.last?.sources == [ResearchSource(title: "Example Post", url: url)])
    #expect(await research.queries.isEmpty)
}

@Test("In Discuss mode, toggleVoice records only into the discussion history")
@MainActor
func toggleVoiceInDiscussModeStaysInDiscuss() async throws {
    let assistant = RecordingDiscussAssistant()
    assistant.planReply = "NONE"
    let model = makeModel(
        speech: QueueSpeech(transcripts: ["Explain black holes"]),
        assistant: assistant,
        defaults: try makeDefaults()
    )
    model.text = "My essay"
    model.mode = .discuss

    model.toggleVoice()
    for _ in 0 ..< 100 where model.discussDraftText.isEmpty {
        try? await Task.sleep(for: .milliseconds(10))
    }
    model.toggleVoice()
    await waitUntilIdle(model)

    #expect(model.text == "My essay")
    #expect(model.mode == .discuss)
    #expect(model.discussion.map(\.text) == ["Explain black holes", assistant.discussReply])
}
