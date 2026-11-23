import Foundation
import Testing
@testable import Verba

private let fullReply = """
Title: Spotting tumors with AI
About: Scientists taught a computer to spot tumors in scans. It works like teaching a child to tell cats from dogs.
How:
- They collected 10,000 labeled scans. Each had a doctor's note.
- They trained a model to match scans to labels.
- They tested it on scans it had never seen.
Results:
- It found 94% of tumors.
- It missed fewer cases than doctors alone.
- It took seconds per scan.
Headline: Found 94% of tumors
Diagram: Collect scans > Train model > Test on new scans
"""

// MARK: - Content

@Test("The whiteboard gets a title, a one-line summary, captioned steps, and the result")
func contentIsBuiltFromTheLesson() throws {
    let lesson = try #require(ArticleLesson.parse(fullReply))
    let content = try #require(DiagramContent(lesson: lesson, fallbackTitle: "Ignored"))

    #expect(content.title == "Spotting tumors with AI")
    #expect(content.summary == "Scientists taught a computer to spot tumors in scans")
    #expect(content.steps.map(\.name) == ["Collect scans", "Train model", "Test on new scans"])
    #expect(content.steps.first?.caption == "They collected 10,000 labeled scans")
    #expect(content.headline == "Found 94% of tumors")
    #expect(content.findings.count == 3)
    #expect(content.hasResult)
}

@Test("Each step gets a picture that matches what happens in it")
func stepsGetIcons() throws {
    let lesson = try #require(ArticleLesson.parse(fullReply))
    let content = try #require(DiagramContent(lesson: lesson, fallbackTitle: ""))

    #expect(content.steps.map(\.icon) == ["externaldrive", "brain.head.profile", "chart.bar"])
    #expect(DiagramIcon.symbol(for: "Send packets over the network") == "network")
    #expect(DiagramIcon.symbol(for: "Something unusual") == "lightbulb")
}

@Test("Without a headline, the first result becomes it and the rest become findings")
func headlineFallsBackToFirstResult() throws {
    let reply = fullReply.replacingOccurrences(of: "Headline: Found 94% of tumors\n", with: "")
    let lesson = try #require(ArticleLesson.parse(reply))
    let content = try #require(DiagramContent(lesson: lesson, fallbackTitle: ""))

    #expect(content.headline == "It found 94% of tumors.")
    #expect(content.findings == ["It missed fewer cases than doctors alone.", "It took seconds per scan."])
}

@Test("Without a title, the page title is used with the site name removed")
func titleFallsBackToThePageTitle() throws {
    let reply = fullReply.replacingOccurrences(of: "Title: Spotting tumors with AI\n", with: "")
    let lesson = try #require(ArticleLesson.parse(reply))

    let named = try #require(DiagramContent(lesson: lesson, fallbackTitle: "How the Internet Works | Example"))
    #expect(named.title == "How the Internet Works")

    let unnamed = try #require(DiagramContent(lesson: lesson, fallbackTitle: ""))
    #expect(unnamed.title == "How it works")
}

@Test("One step is not enough to make a diagram")
func singleStepHasNoDiagram() {
    let lesson = ArticleLesson(about: "x", how: ["a"], results: [], diagram: ["Only step"])

    #expect(DiagramContent(lesson: lesson, fallbackTitle: "") == nil)
}

@Test("Long text is cut at a word boundary with an ellipsis")
func shortenCutsAtWords() {
    #expect(DiagramContent.shorten("one two three four five", to: 12) == "one two…")
    #expect(DiagramContent.shorten("short", to: 12) == "short")
}

// MARK: - Layout

@Test("Four steps fit on one row, and more wrap onto two")
func stepsWrapAfterFour() {
    let one = WhiteboardLayout(stepCount: 4, hasResult: true)
    #expect(one.rows == 1)
    #expect(one.perRow == 4)

    let two = WhiteboardLayout(stepCount: 6, hasResult: true)
    #expect(two.rows == 2)
    #expect(two.perRow == 3)
    #expect(two.boardSize.height > one.boardSize.height)
}

@Test("Everything stays on the board and the result sits below the last step")
func layoutStaysOnTheBoard() {
    let layout = WhiteboardLayout(stepCount: 6, hasResult: true)
    let board = CGRect(origin: .zero, size: layout.boardSize)

    for index in 0..<6 {
        #expect(board.contains(layout.cardFrame(index)))
    }
    #expect(board.contains(layout.resultFrame))
    #expect(layout.resultFrame.minY > layout.cardFrame(5).maxY)
}

@Test("A short last row is centered")
func shortRowIsCentered() {
    let layout = WhiteboardLayout(stepCount: 5, hasResult: false)
    let first = layout.cardFrame(3)
    let last = layout.cardFrame(4)

    #expect(abs(first.minX + last.maxX - WhiteboardLayout.width) < 0.001)
}

@Test("Without a result the board is shorter")
func boardIsShorterWithoutResult() {
    let with = WhiteboardLayout(stepCount: 3, hasResult: true)
    let without = WhiteboardLayout(stepCount: 3, hasResult: false)

    #expect(without.boardSize.height < with.boardSize.height)
}
