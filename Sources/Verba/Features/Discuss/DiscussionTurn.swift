import Foundation

/// A verified web or article source consulted before answering in Discuss mode.
struct ResearchSource: Codable, Equatable, Identifiable, Sendable {
    var id: String { url.absoluteString }
    let title: String
    let url: URL
}

/// One message in a Discuss mode conversation, either spoken by the user or answered by Verba.
struct DiscussionTurn: Codable, Equatable, Identifiable, Sendable {
    enum Role: String, Codable, Equatable, Sendable {
        case user
        case assistant
    }

    let id: UUID
    let role: Role
    let text: String
    let date: Date
    let sources: [ResearchSource]
    /// A short honesty note shown under a reply, like "No web sources found." Nil when there is nothing to flag.
    let note: String?

    init(
        id: UUID = UUID(),
        role: Role,
        text: String,
        date: Date = .now,
        sources: [ResearchSource] = [],
        note: String? = nil
    ) {
        self.id = id
        self.role = role
        self.text = text
        self.date = date
        self.sources = sources
        self.note = note
    }
}
