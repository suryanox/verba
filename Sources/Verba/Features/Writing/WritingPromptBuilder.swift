import Foundation

struct WritingPromptBuilder {
    func prompt(for action: WritingAction, text: String) -> String {
        let instruction: String
        switch action {
        case .answerPrompt:
            return answerPrompt(for: text)
        case .condenseNotes:
            return notesPrompt(for: text)
        case .explainArticle:
            return teacherPrompt(for: text)
        case .planResearch:
            return researchPlanPrompt(for: text)
        case .discuss:
            return discussPrompt(for: text)
        case .makeDiagram:
            return diagramPrompt(for: text)
        case .improveGrammar:
            instruction = "Correct grammar, spelling, punctuation, and awkward phrasing."
        case .professionalize:
            instruction = "Rewrite this in a clear, polished, professional tone."
        case .makeConcise:
            instruction = "Make this more concise while preserving the meaning."
        case let .changeTone(tone):
            instruction = "Rewrite this using a \(tone) tone while preserving the meaning."
        }

        return """
        \(instruction)

        Preserve the original meaning exactly. Do not change the subject, speaker, grammatical person, \
        pronouns, tense, aspect, modality, negation, facts, quantities, names, or point of view. \
        If the text says "I", keep it in first person. Do not invent, omit, or add information. \
        Only make the smallest changes required by the requested operation.
        Return only the rewritten text, without quotation marks or commentary.

        Text:
        \(text)
        """
    }

    private func answerPrompt(for request: String) -> String {
        """
        Follow the request below and write exactly what it asks for.

        The request was dictated by voice, so ignore filler words and minor transcription mistakes.
        Return only the finished text, without quotation marks, a preamble, or commentary.

        Request:
        \(request)
        """
    }

    private func notesPrompt(for part: String) -> String {
        """
        Below is one part of a longer article. Write short bullet notes of its key facts and ideas.

        Pay most attention to three things: what the work is about, how it was done (the method or steps), \
        and what was found (results, numbers, outcomes).

        Use at most 8 bullets, each one short line starting with "- ".
        Only use what the text says. Do not add outside knowledge, opinions, or commentary.

        Text:
        \(part)
        """
    }

    private func teacherPrompt(for article: String) -> String {
        """
        You are an old-school teacher explaining an article to a complete beginner who knows nothing about \
        the subject.

        Answer in exactly this format, in plain text with no markdown symbols:

        Title: three to six words naming the subject
        About: one or two short sentences saying what this is really about and why it matters.
        How:
        - three to five short steps, in order, showing how they did it or how it works
        Results:
        - two to four short lines saying what they found or what came out of it
        Headline: the single most important result in under eight words, with numbers if the article has them
        Diagram: three to five very short step names (two to four words each) separated by ">" \
        (optionally prefix steps with [Trigger], [API], [Decision], [Store], or [Output], and label edges with -[why]->)

        Rules:
        - Teach the idea itself. Never write "this article", "the author", "the text", or "the piece".
        - Use short, plain words. Explain any technical word the first time you use it.
        - Put one simple everyday comparison inside About or How.
        - No hype, no filler, no buzzwords, no opinions.
        - Use only facts found below. Never invent details or numbers.
        - If the article does not say how it was done, or what the results were, write "Not stated." \
        for that part instead of guessing.
        - The Diagram steps must follow the same order as the How steps.
        - Keep the whole answer under 170 words.

        Article:
        \(article)
        """
    }

    private func researchPlanPrompt(for context: String) -> String {
        """
        Decide whether answering the user's latest message requires external factual research.

        Resolve pronouns or follow-up references using the conversation history.
        Reply with exactly ONE line and nothing else:
        - SEARCH: <2 to 6 focused search keywords> — when facts, definitions, people, events, \
        science, technology, comparisons, or verification would make the answer smarter and more accurate.
        - NONE — only when the request is purely conversational, asks to rephrase your previous reply, \
        or depends solely on the existing conversation or draft.

        Privacy: the keywords are sent to a public search engine. Use only general topic words. Never include \
        names of private people, personal details, or anything from the user's own writing.

        \(context)
        """
    }

    private func discussPrompt(for context: String) -> String {
        """
        You are Verba in Discuss mode: an intelligent, analytical, well-researched conversational partner.

        Think carefully, verify facts against the Research Notes below first, and only then respond.
        Your reply must follow all 7 C's of English communication:
        1. Clear: use plain, unambiguous wording and direct structure.
        2. Concise: keep it brief (usually 2 to 5 sentences or tight bullets) with zero filler or preamble.
        3. Concrete: give specific facts, numbers, and examples instead of vague generalities.
        4. Correct: stay faithful to verified facts and conversation context; use exact grammar and punctuation.
        5. Coherent: connect logically to the prior turns in the conversation history.
        6. Complete: answer the full question, and state uncertainty plainly if research is incomplete.
        7. Courteous: keep a calm, respectful, constructive tone.

        Rules:
        - The user's message was spoken by voice; ignore filler words and minor speech-to-text glitches.
        - Research Notes come from a quick web lookup and may be incomplete or off-topic. Use only what is \
        relevant, and ignore the rest.
        - If the notes do not cover the question, say so in one short clause, then answer from what you know \
        and mark it as unverified.
        - Never invent facts, numbers, quotes, or sources.
        - Return only your reply text, without quotation marks or meta-commentary.

        \(context)
        """
    }

    private func diagramPrompt(for text: String) -> String {
        """
        Turn the notes below into a clean, accurate visual flow diagram.

        Answer in exactly this format, in plain text with no markdown symbols:

        Title: three to six words naming the system or process
        About: one short sentence summarizing what this flow does.
        How:
        - three to six short steps, in exact execution or logical order
        Results:
        - one to three key outcomes or invariants (or "Not stated.")
        Headline: the single main outcome in under eight words (or "Not stated.")
        Diagram: three to six short step names (two to four words each) separated by " > " or " -[short label]-> ". \
        Prefix steps with [Trigger], [API], [Process], [Decision], [Store], or [Output] when applicable.

        Rules:
        - Use only facts present in the text below. Never invent components or metrics.
        - Keep step labels crisp and specific.

        Text:
        \(text)
        """
    }
}
