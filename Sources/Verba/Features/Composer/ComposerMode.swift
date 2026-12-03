/// What the person is doing. The bottom controls change to match.
enum ComposerMode: Equatable {
    /// Writing and editing: the full toolbar.
    case normal
    /// Dictating a prompt for the AI: just the Ask button.
    case prompt
    /// Explaining an article link: just the link field.
    case explain
    /// Voice-only conversation with research-backed, 7-C's text replies and preserved history.
    case discuss
}
