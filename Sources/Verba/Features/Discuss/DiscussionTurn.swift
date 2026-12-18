import Foundation

struct ResearchSource: Codable, Equatable, Identifiable, Sendable {
    var id: String { url.absoluteString }
    let title: String
    let url: URL
}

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
