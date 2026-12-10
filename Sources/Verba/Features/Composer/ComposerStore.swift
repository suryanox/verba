import Foundation

/// Saves the draft, its title, the version history, and the Discuss transcript in UserDefaults.
struct ComposerStore {
    static let historyLimit = 40
    static let discussionLimit = 40

    private static let textKey = "verba.draft.text"
    private static let titleKey = "verba.draft.title"
    private static let historyKey = "verba.history"
    private static let discussionKey = "verba.discussion"
    private static let webResearchKey = "verba.discuss.webResearch"

    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    func loadText() -> String {
        defaults.string(forKey: Self.textKey) ?? ""
    }

    func loadTitle() -> String {
        defaults.string(forKey: Self.titleKey) ?? ""
    }

    func loadHistory() -> [DocumentVersion] {
        guard let data = defaults.data(forKey: Self.historyKey) else { return [] }
        return (try? JSONDecoder().decode([DocumentVersion].self, from: data)) ?? []
    }

    func loadDiscussion() -> [DiscussionTurn] {
        guard let data = defaults.data(forKey: Self.discussionKey) else { return [] }
        return (try? JSONDecoder().decode([DiscussionTurn].self, from: data)) ?? []
    }

    /// Web research is on unless the person has turned it off.
    func loadWebResearch() -> Bool {
        defaults.object(forKey: Self.webResearchKey) as? Bool ?? true
    }

    func saveDraft(text: String, title: String) {
        defaults.set(text, forKey: Self.textKey)
        defaults.set(title, forKey: Self.titleKey)
    }

    func saveHistory(_ history: [DocumentVersion]) {
        guard let data = try? JSONEncoder().encode(history) else { return }
        defaults.set(data, forKey: Self.historyKey)
    }

    func saveWebResearch(_ isOn: Bool) {
        defaults.set(isOn, forKey: Self.webResearchKey)
    }

    func saveDiscussion(_ turns: [DiscussionTurn]) {
        let trimmed = Array(turns.suffix(Self.discussionLimit))
        guard let data = try? JSONEncoder().encode(trimmed) else { return }
        defaults.set(data, forKey: Self.discussionKey)
    }
}
