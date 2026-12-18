import AppKit
import Foundation

extension ComposerViewModel {
    /// True when the last thing said got no answer, such as after an error. The thread then offers to try again.
    var canRetryDiscussion: Bool {
        !isBusy && !isRecording && discussion.last?.role == .user
    }

    /// Adds a spoken message to the thread straight away, so it is never lost if the answer fails,
    /// then researches and replies. The history sent along does not include this message twice.
    func sendDiscussionMessage(_ message: String) {
        discussDraftText = ""
        guard !message.isEmpty else { return }

        let priorTurns = discussion
        addDiscussionTurn(DiscussionTurn(role: .user, text: message))
        requestDiscussionReply(to: message, after: priorTurns)
    }

    /// Asks again for the last message, without repeating it in the history.
    func retryDiscussion() {
        guard canRetryDiscussion, let last = discussion.last else { return }
        requestDiscussionReply(to: last.text, after: Array(discussion.dropLast()))
    }

    private func requestDiscussionReply(to message: String, after priorTurns: [DiscussionTurn]) {
        discussStatus = "Researching…"
        setPhase(.enhancing(.discuss))

        let draftSnapshot = includeDraftInDiscussion && hasContent ? text : nil
        let webResearch = webResearchEnabled

        Task { [weak self] in
            guard let self else { return }
            let service = DiscussService(
                assistant: writingAssistant,
                articleFetcher: articleFetcher,
                researchFetcher: researchFetcher
            )
            do {
                let reply = try await service.respond(
                    to: message,
                    history: priorTurns,
                    draftText: draftSnapshot,
                    webResearch: webResearch
                ) { [weak self] status in
                    self?.discussStatus = status
                }
                addDiscussionTurn(
                    DiscussionTurn(role: .assistant, text: reply.text, sources: reply.sources, note: reply.note)
                )
                discussStatus = ""
                setPhase(.ready)
            } catch {
                discussStatus = ""
                fail(error)
            }
        }
    }

    private func addDiscussionTurn(_ turn: DiscussionTurn) {
        discussion.append(turn)
        if discussion.count > ComposerStore.discussionLimit {
            discussion.removeFirst(discussion.count - ComposerStore.discussionLimit)
        }
        store.saveDiscussion(discussion)
    }

    func clearDiscussion() {
        guard !isBusy, !isRecording else { return }
        discussion = []
        store.saveDiscussion([])
    }

    func copyDiscussionTurn(_ turn: DiscussionTurn) {
        guard !turn.text.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(turn.text, forType: .string)
    }

    func appendDiscussionTurnToDraft(_ turn: DiscussionTurn) {
        guard !turn.text.isEmpty else { return }
        saveVersion("Before discussion note")
        append(turn.text)
        saveVersion("Discussion note")
    }

    /// Turns any draft or discussion reply into a Whiteboard + Mermaid diagram.
    func visualize(_ sourceText: String, fallbackTitle: String = "Flow Diagram") {
        let trimmed = sourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isBusy, !isRecording else { return }
        setPhase(.enhancing(.makeDiagram))

        Task { [weak self] in
            guard let self else { return }
            do {
                let raw = try await writingAssistant.transform(trimmed, using: .makeDiagram)
                let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                if let lesson = ArticleLesson.parse(cleaned),
                   let built = DiagramContent(lesson: lesson, fallbackTitle: fallbackTitle) {
                    diagram = built
                    bumpDiagramRevision()
                    setPhase(.ready)
                } else {
                    fail(DiagramError.notEnoughSteps)
                }
            } catch {
                fail(error)
            }
        }
    }
}

enum DiagramError: Error, Equatable, LocalizedError {
    case notEnoughSteps

    var errorDescription: String? {
        switch self {
        case .notEnoughSteps:
            "Couldn't extract enough connected steps to draw a diagram from this text."
        }
    }
}
