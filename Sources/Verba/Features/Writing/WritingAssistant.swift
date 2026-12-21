import Foundation

enum WritingAction: Equatable, Sendable {
    case improveGrammar
    case professionalize
    case makeConcise
    case changeTone(String)

    case answerPrompt

    case condenseNotes

    case explainArticle

    case planResearch

    case discuss

}

extension WritingAction {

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
        }
    }
}

@MainActor
protocol WritingAssistant {
    func transform(_ text: String, using action: WritingAction) async throws -> String
}
