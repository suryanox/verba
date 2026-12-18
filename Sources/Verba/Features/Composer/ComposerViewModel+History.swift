import Foundation

extension ComposerViewModel {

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

    func submitLink(_ input: String) {
        if isDiscussMode {
            discussLink(input)
        } else {
            explainLink(input)
        }
    }

    func explainLink(_ input: String) {
        guard !isBusy, !isRecording else { return }
        guard let url = ArticleURL.parse(input) else {
            fail(ArticleError.invalidURL)
            return
        }
        saveVersion("Before link explanation")
        setPhase(.enhancing(.explainArticle))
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
                    bumpDiagramRevision()
                } else {
                    diagram = nil
                }
                setPhase(.ready)
                mode = .normal
                saveVersion("Link explanation")
            } catch {
                fail(error)
            }
            linkStatus = ""
        }
    }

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
            failReset()
        }
    }

    func openSpeechSettings() {
        SystemSettings.openSpeechRecognition()
    }
}
