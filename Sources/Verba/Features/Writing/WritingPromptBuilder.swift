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
        Below is one part of a longer engineering article. Extract factual notes for another teacher to use.

        Preserve exact numbers, dates, names, component names, algorithms, interfaces, architecture choices, \
        failure modes, tradeoffs, and causal relationships. Keep technical details that explain how the system \
        works, not just the headline result.

        Use at most 14 bullets, each one or two short lines starting with "- ". Do not repeat a fact unless the \
        second mention adds a different mechanism or consequence.
        Only use what the text says. Do not add outside knowledge, opinions, or commentary.

        Text:
        \(part)
        """
    }

    private func teacherPrompt(for article: String) -> String {
        """
        You are a patient engineering teacher explaining a technical article to a smart beginner.
        Make the underlying idea understandable, not merely a shorter version of the source.

        Answer in exactly this format, in plain text with no markdown symbols:

        Title: three to six words naming the subject
        About: two or three short sentences explaining the problem, the core idea, and why it matters.
        How:
        - six to ten distinct steps, in order, showing the implementation or experiment from input to outcome
        Technical details:
        - five to ten concrete details about components, data flow, interfaces, algorithms, architecture, or safeguards
        Results:
        - four to eight concrete findings, metrics, dates, scale figures, or observed outcomes
        Tradeoffs:
        - two to five limitations, risks, costs, compatibility constraints, or deliberate compromises
        Headline: the single most important result in under eight words, with numbers if the article has them

        Rules:
        - Teach the idea itself. Never write "this article", "the author", "the text", or "the piece".
        - For engineering topics, name the important components, data flow, interfaces, algorithms, constraints,
          tests, and rollout mechanisms that the source actually describes. Explain each technical word the first
          time you use it.
        - Include one concrete example or everyday comparison inside About or How.
        - Call out an important tradeoff, failure mode, or limitation when the source states one.
        - Keep cause and effect explicit: say why each step happens and what it produces.
        - Every How step must add a new phase. Do not repeat a result as a step. Put implementation details in
          Technical details and metrics or outcomes in Results.
        - No hype, no filler, no buzzwords, no opinions.
        - Use only facts found below. Never invent details or numbers.
        - If the article does not say how it was done, or what the results were, write "Not stated." \
        for that part instead of guessing.
        - Keep the whole answer under 650 words.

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

}
