import Foundation

enum WritingAction: Equatable, Sendable {
    case improveGrammar
    case professionalize
    case makeConcise
    case changeTone(String)
    /// Treats the text as an instruction to follow, rather than text to rewrite.
    case answerPrompt
    /// Pulls the key facts out of one part of a long article, as short notes.
    case condenseNotes
    /// Explains an article like a patient teacher talking to a complete beginner.
    case explainArticle
    /// Decides what search query (if any) is needed before answering in Discuss mode.
    case planResearch
    /// Replies in Discuss mode using conversation history, research notes, and the 7 C's of English.
    case discuss
    /// Turns notes or an explanation into a structured diagram specification.
    case makeDiagram
}

extension WritingAction {
    /// A short lowercase name used in history labels, like "grammar fix".
    var label: String {
        switch self {
        case .improveGrammar: "grammar fix"
        case .professionalize: "polish"
        case .makeConcise: "shorten"
        case let .changeTone(tone): "\(tone.lowercased()) tone"
        case .answerPrompt: "prompt"
        case .condenseNotes: "notes"
        case .explainArticle: "link explanation"
        case .planResearch: "research"
        case .discuss: "discussion"
        case .makeDiagram: "diagram"
        }
    }
}

@MainActor
protocol WritingAssistant {
    func transform(_ text: String, using action: WritingAction) async throws -> String
}
