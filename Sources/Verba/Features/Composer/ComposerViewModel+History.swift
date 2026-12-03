import Foundation

extension ComposerViewModel {
    // MARK: - History

    /// Stores a snapshot unless it is empty or identical to the newest one.
    func saveVersion(_ label: String) {
        guard hasContent, history.first?.text != text else { return }
        let version = DocumentVersion(id: UUID(), date: .now, label: label, text: text)
        history.insert(version, at: 0)
        if history.count > ComposerStore.historyLimit {
            history.removeLast(history.count - ComposerStore.historyLimit)
        }
        store.saveHistory(history)
    }

    func restore(_ version: DocumentVersion) {
        guard canRestoreHistory else { return }
        saveVersion("Before restore")
        text = version.text
    }

    func deleteVersion(_ version: DocumentVersion) {
        history.removeAll { $0.id == version.id }
        store.saveHistory(history)
    }

    func clearHistory() {
        history = []
        store.saveHistory(history)
    }

    // MARK: - Export and settings

    func exportDocument() {
        do {
            try DocumentExporter.export(text: text, title: title)
        } catch {
            fail(error)
        }
    }

    func dismissDiagram() {
        diagram = nil
    }

    func dismissError() {
        if case .error = phase {
            setPhase(.ready)
        }
    }

    func openSpeechSettings() {
        SystemSettings.openSpeechRecognition()
    }
}
