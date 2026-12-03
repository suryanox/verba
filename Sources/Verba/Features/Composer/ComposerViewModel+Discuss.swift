import AppKit
import Foundation

extension ComposerViewModel {
    /// Sends a voice-dictated message along with conversation history, researches first, and stays in Discuss mode.
    func sendDiscussionMessage(_ message: String) {
        guard !message.isEmpty else {
            discussDraftText = ""
            return
        }
        discussDraftText = ""
        discussPendingMessage = message
        discussStatus = "Researching…"
        setPhase(.enhancing(.discuss))

        let historySnapshot = discussion
        let draftSnapshot = includeDraftInDiscussion && hasContent ? text : nil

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
                    history: historySnapshot,
                    draftText: draftSnapshot
                ) { [weak self] status in
                    self?.discussStatus = status
                }
                discussion.append(DiscussionTurn(role: .user, text: message))
                discussion.append(
                    DiscussionTurn(role: .assistant, text: reply.text, sources: reply.sources)
                )
                if discussion.count > ComposerStore.discussionLimit {
                    discussion.removeFirst(discussion.count - ComposerStore.discussionLimit)
                }
                store.saveDiscussion(discussion)
                discussPendingMessage = ""
                discussStatus = ""
                setPhase(.ready)
            } catch {
                discussPendingMessage = ""
                discussStatus = ""
                fail(error)
            }
        }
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
}
