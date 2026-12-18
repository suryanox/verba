import AppKit
import Foundation

enum ComposerPhase: Equatable {
    case ready
    case recording(startedAt: Date)
    case enhancing(WritingAction)
    case error(String)
}

/// A saved snapshot of the document that can be restored from the History popover.
struct DocumentVersion: Identifiable, Codable, Equatable {
    let id: UUID
    let date: Date
    let label: String
    let text: String
}

@MainActor
final class ComposerViewModel: ObservableObject {
    static let tones = ["Friendly", "Casual", "Confident", "Warm", "Persuasive", "Formal"]

    @Published var text = "" {
        didSet { scheduleDraftSave() }
    }

    @Published var title = "" {
        didSet { scheduleDraftSave() }
    }

    @Published private(set) var phase: ComposerPhase = .ready
    @Published private(set) var hasCopied = false
    /// Newest first.
    @Published var history: [DocumentVersion] = []
    /// Which kind of work the person is doing. The bottom controls change to match.
    @Published var mode: ComposerMode = .normal
    /// The prompt being dictated, or answered, in prompt mode.
    @Published private(set) var promptText = ""
    /// What the link explainer is doing right now, like "Reading the page…".
    @Published private(set) var linkStatus = ""
    /// What the whiteboard shows after explaining a link. Nil when there is nothing to draw.
    @Published var diagram: DiagramContent?
    /// Incremented whenever a new diagram is generated so the sheet opens even if content matches.
    @Published private(set) var diagramRevision = 0
    /// True when the current error is about speech permissions, so the banner can offer to open Settings.
    @Published private(set) var errorOpensSettings = false
    /// Conversation turns in Discuss mode, oldest first.
    @Published var discussion: [DiscussionTurn] = []
    /// Live speech text being captured in Discuss mode before sending.
    @Published var discussDraftText = ""
    /// When on, Discuss mode may look things up on Wikipedia and DuckDuckGo. Turn it off to stay fully offline.
    @Published var webResearchEnabled = true {
        didSet { store.saveWebResearch(webResearchEnabled) }
    }
    /// Live status shown while Discuss mode researches and synthesizes a reply.
    @Published var discussStatus = ""
    /// When true and the draft is non-empty, Discuss mode shares the draft as context.
    @Published var includeDraftInDiscussion = false

    private let liveSpeech: LiveSpeechSession
    let writingAssistant: WritingAssistant
    let articleFetcher: any ArticleFetching
    let researchFetcher: any ResearchFetching
    let store: ComposerStore
    private var baseText = ""
    private var recordingGeneration = 0
    private var draftTask: Task<Void, Never>?
    private var snapshotTask: Task<Void, Never>?

    init(
        liveSpeech: LiveSpeechSession = SpeechLiveSession(),
        writingAssistant: WritingAssistant? = nil,
        articleFetcher: any ArticleFetching = URLSessionArticleFetcher(),
        researchFetcher: any ResearchFetching = WebResearchFetcher(),
        defaults: UserDefaults = .standard
    ) {
        self.liveSpeech = liveSpeech
        self.writingAssistant = writingAssistant ?? WritingAssistantFactory.make()
        self.articleFetcher = articleFetcher
        self.researchFetcher = researchFetcher
        store = ComposerStore(defaults: defaults)
        text = store.loadText()
        title = store.loadTitle()
        history = store.loadHistory()
        discussion = store.loadDiscussion()
        webResearchEnabled = store.loadWebResearch()
    }

    // MARK: - State

    var isRecording: Bool {
        if case .recording = phase {
            return true
        }
        return false
    }

    var isBusy: Bool {
        switch phase {
        case .enhancing: true
        default: false
        }
    }

    var hasContent: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var canRestoreHistory: Bool {
        !isRecording && !isBusy
    }

    var isPromptActive: Bool {
        (isPromptMode && isRecording) || phase == .enhancing(.answerPrompt)
    }

    var isLinkActive: Bool {
        phase == .enhancing(.explainArticle)
    }

    var isDiscussMode: Bool {
        mode == .discuss
    }

    var isDiscussActive: Bool {
        (isDiscussMode && isRecording) || phase == .enhancing(.discuss)
    }

    /// In prompt mode, dictation is sent to the on-device AI as an instruction instead of being typed in.
    var isPromptMode: Bool {
        get { mode == .prompt }
        set { mode = newValue ? .prompt : .normal }
    }

    // MARK: - Modes

    /// Brings back the full toolbar, unless the microphone or the AI is busy.
    func exitMode() {
        guard mode != .normal, !isBusy, !isRecording else { return }
        mode = .normal
    }

    // MARK: - Dictation

    func toggleRecording() {
        if isRecording {
            stopRecording()
        } else if !isBusy {
            startRecording()
        }
    }

    /// Starts or sends a voice Ask AI prompt directly from the primary Ask button.
    func toggleAsk() {
        if isRecording {
            stopRecording()
        } else if !isBusy {
            mode = .prompt
            startRecording()
        }
    }

    func startRecording() {
        recordingGeneration += 1
        let generation = recordingGeneration
        let capturedMode = mode
        switch capturedMode {
        case .prompt:
            promptText = ""
        case .discuss:
            discussDraftText = ""
        case .normal, .explain:
            saveVersion("Before dictation")
            baseText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        phase = .recording(startedAt: .now)
        hasCopied = false
        Task { [weak self] in
            guard let self else { return }
            do {
                let partialTexts = try await liveSpeech.start()
                for await partialText in partialTexts {
                    guard recordingGeneration == generation, isRecording else { return }
                    receive(partialText, for: capturedMode)
                }
                guard recordingGeneration == generation, isRecording else {
                    liveSpeech.stop()
                    return
                }
            } catch {
                guard recordingGeneration == generation else { return }
                fail(error, opensSettings: true)
            }
        }
    }

    /// Routes live speech to the active mode's surface or into the document.
    private func receive(_ partialText: String, for capturedMode: ComposerMode) {
        switch capturedMode {
        case .prompt:
            promptText = partialText
        case .discuss:
            discussDraftText = partialText
        case .normal, .explain:
            let separator = baseText.isEmpty ? "" : " "
            text = baseText + separator + partialText
        }
    }

    func stopRecording() {
        guard isRecording else { return }

        recordingGeneration += 1
        liveSpeech.stop()
        baseText = ""
        phase = .ready

        switch mode {
        case .prompt:
            sendPrompt(promptText.trimmingCharacters(in: .whitespacesAndNewlines))
        case .discuss:
            sendDiscussionMessage(discussDraftText.trimmingCharacters(in: .whitespacesAndNewlines))
        case .normal, .explain:
            saveVersion("Dictation")
        }
    }

    /// Stops listening without sending anything to the AI.
    func cancelPrompt() {
        guard isRecording else { return }

        recordingGeneration += 1
        liveSpeech.stop()
        promptText = ""
        discussDraftText = ""
        phase = .ready
    }

    // MARK: - Writing tools

    func apply(_ action: WritingAction) {
        guard hasContent, !isBusy, !isRecording else { return }
        let original = text
        saveVersion("Before \(action.label)")
        phase = .enhancing(action)
        Task { [weak self] in
            guard let self else { return }
            do {
                text = try await writingAssistant.transform(original, using: action)
                phase = .ready
                saveVersion(action.label.capitalized)
            } catch {
                fail(error)
            }
        }
    }

    /// Sends a dictated prompt to the AI and appends its answer below the existing text.
    private func sendPrompt(_ prompt: String) {
        guard !prompt.isEmpty else {
            promptText = ""
            return
        }
        saveVersion("Before prompt")
        phase = .enhancing(.answerPrompt)
        Task { [weak self] in
            guard let self else { return }
            do {
                append(try await writingAssistant.transform(prompt, using: .answerPrompt))
                promptText = ""
                phase = .ready
                mode = .normal
                saveVersion("Prompt")
            } catch {
                promptText = ""
                fail(error)
            }
        }
    }

    /// Reads an article and adds a plain-language explanation of it below the existing text.
    func explainLink(_ input: String) {
        guard !isBusy, !isRecording else { return }
        guard let url = ArticleURL.parse(input) else {
            fail(ArticleError.invalidURL)
            return
        }
        saveVersion("Before link explanation")
        phase = .enhancing(.explainArticle)
        Task { [weak self] in
            guard let self else { return }
            let explainer = ArticleExplainer(fetcher: articleFetcher, assistant: writingAssistant)
            do {
                let result = try await explainer.explain(url) { [weak self] status in
                    self?.linkStatus = status
                }
                append(result.formatted)
                if let built = result.diagram {
                    diagram = built
                    diagramRevision += 1
                } else {
                    diagram = nil
                }
                phase = .ready
                mode = .normal
                saveVersion("Link explanation")
            } catch {
                fail(error)
            }
            linkStatus = ""
        }
    }

    func append(_ block: String) {
        let existing = text.trimmingCharacters(in: .whitespacesAndNewlines)
        text = existing.isEmpty ? block : existing + "\n\n" + block
    }

    func setPhase(_ newPhase: ComposerPhase) {
        phase = newPhase
    }

    func bumpDiagramRevision() {
        diagramRevision += 1
    }

    func fail(_ error: Error, opensSettings: Bool = false) {
        errorOpensSettings = opensSettings
        phase = .error(error.localizedDescription)
    }

    func failReset() {
        errorOpensSettings = false
        phase = .ready
    }

    // MARK: - Document

    func copyText() {
        guard !text.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        hasCopied = true
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            self?.hasCopied = false
        }
    }

    func clear() {
        guard !isBusy else { return }
        recordingGeneration += 1
        saveVersion("Before clear")
        text = ""
        diagram = nil
        liveSpeech.stop()
        baseText = ""
        phase = .ready
        hasCopied = false
    }

    // MARK: - Persistence

    /// Writes the draft and a final snapshot immediately. Call this before the app quits.
    func flushDraft() {
        draftTask?.cancel()
        snapshotTask?.cancel()
        store.saveDraft(text: text, title: title)
        saveVersion("Autosave")
    }

    private func scheduleDraftSave() {
        draftTask?.cancel()
        draftTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled, let self else { return }
            store.saveDraft(text: text, title: title)
        }

        // After a pause in typing, keep a snapshot so there is always something to go back to.
        snapshotTask?.cancel()
        snapshotTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(10))
            guard !Task.isCancelled, let self, !isRecording, !isBusy else { return }
            saveVersion("Autosave")
        }
    }
}
