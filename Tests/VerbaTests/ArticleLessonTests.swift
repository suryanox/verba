import Testing
@testable import Verba

private let structuredReply = """
Title: Tumor Detection
About: Scientists taught a computer to spot tumors in scans, like teaching a child to tell cats from dogs.
How:
- They collected 10,000 labeled scans.
- They trained a model to match scans to labels.
- They tested it on scans it had never seen.
Results:
- It found 94% of tumors.
- It missed fewer cases than doctors alone.
Headline: Found 94% of tumors
"""

@Test("A well-formed reply is read into its sections")
func lessonIsParsed() throws {
    let lesson = try #require(ArticleLesson.parse(structuredReply))
    #expect(lesson.title == "Tumor Detection")
    #expect(lesson.about.hasPrefix("Scientists taught a computer"))
    #expect(lesson.how.count == 3)
    #expect(lesson.results == ["It found 94% of tumors.", "It missed fewer cases than doctors alone."])
}

@Test("Bold labels, numbered steps, and star bullets are accepted")
func lessonToleratesSimpleMarkdown() throws {
    let reply = """
    **About:** A new way to store energy.
    **How:**
    1. A step
    2. Next step
    **Results:**
    * Result one
    """
    let lesson = try #require(ArticleLesson.parse(reply))
    #expect(lesson.about == "A new way to store energy.")
    #expect(lesson.how == ["A step", "Next step"])
    #expect(lesson.results == ["Result one"])
}

@Test("Parts the article does not state are shown as Not stated")
func notStatedIsHandled() throws {
    let lesson = try #require(ArticleLesson.parse("About: A study of sleep.\nHow:\n- They asked people about their sleep.\nResults: Not stated."))
    #expect(lesson.results.isEmpty)
    #expect(lesson.formatted().contains("What they found\nNot stated."))
}

@Test("The formatted lesson has no diagram section")
func lessonIsFormatted() throws {
    let text = try #require(ArticleLesson.parse(structuredReply)).formatted()
    #expect(text.contains("How it works\n1. They collected 10,000 labeled scans."))
    #expect(text.contains("What they found\n- It found 94% of tumors."))
    #expect(!text.contains("Diagram"))
}

@Test("Technical details and tradeoffs are preserved")
func lessonKeepsEngineeringDetails() throws {
    let lesson = try #require(ArticleLesson.parse("""
    About: A renderer rewrite.
    How:
    - Route traffic gradually.
    Technical details:
    - Requests use typed stages.
    Results:
    - CPU fell by half.
    Tradeoffs:
    - Both systems had to remain compatible.
    """))

    #expect(lesson.details == ["Requests use typed stages."])
    #expect(lesson.tradeoffs == ["Both systems had to remain compatible."])
    #expect(lesson.formatted().contains("Technical details\n- Requests use typed stages."))
    #expect(lesson.formatted().contains("Tradeoffs and limits\n- Both systems had to remain compatible."))
}
