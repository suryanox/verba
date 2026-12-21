import SwiftUI

struct AskAndExplainBar: View {
    @ObservedObject var model: ComposerViewModel
    let theme: ComposerTheme

    @State private var link = ""
    @State private var submittedLink = false

    private var trimmedLink: String {
        link.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var hasValidLink: Bool {
        ArticleURL.parse(link) != nil
    }

    private var canSubmitLink: Bool {
        !trimmedLink.isEmpty && !model.isBusy && !model.isRecording
    }

    var body: some View {
        DockGroup(theme: theme) {
            discussToggle

            if model.isDiscussMode {
                resetDiscussionButton
            }

            DockDivider(theme: theme)

            DictationButton(model: model, theme: theme, showTitle: true)

            DockDivider(theme: theme)

            linkField
        }
        .onChange(of: model.isBusy) { _, isBusy in
            guard !isBusy, submittedLink else { return }
            if model.phase == .ready {
                link = ""
            }
            submittedLink = false
        }
    }

    private var resetDiscussionButton: some View {
        Button {
            model.clearDiscussion()
        } label: {
            Label("Reset", systemImage: "arrow.counterclockwise")
                .font(.system(size: 12.5, weight: .medium))
                .padding(.horizontal, 10)
                .frame(minHeight: 34)
        }
        .buttonStyle(DockButtonStyle(theme: theme))
        .disabled(model.isBusy || model.isRecording || model.discussion.isEmpty)
        .help("Reset Discuss history")
    }

    private var discussToggle: some View {
        Button {
            model.mode = model.isDiscussMode ? .normal : .discuss
        } label: {
            HStack(spacing: 6) {
                Image(systemName: model.isDiscussMode ? "checkmark.square.fill" : "square")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(model.isDiscussMode ? theme.accent : theme.muted)
                Text("Discuss")
                    .font(.system(size: 12.5, weight: .medium))
            }
            .padding(.horizontal, 10)
            .frame(minHeight: 34)
        }
        .buttonStyle(DockButtonStyle(theme: theme))
        .keyboardShortcut("d", modifiers: .command)
        .disabled(model.isBusy || model.isRecording)
        .help("Voice & link discussion with conversation history  ⌘D")
    }

    private var linkField: some View {
        HStack(spacing: 8) {
            Image(systemName: "link")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(theme.muted)
                .padding(.leading, 4)

            TextField(
                model.isDiscussMode ? "Paste a link to discuss…" : "Paste a link to explain…",
                text: $link
            )
            .textFieldStyle(.plain)
            .font(.system(size: 13))
            .foregroundStyle(theme.text)
            .disabled(model.isBusy || model.isRecording)
            .onSubmit(submit)

            if !link.isEmpty, !model.isBusy {
                Button {
                    link = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(theme.muted.opacity(0.7))
                        .frame(width: 20, height: 20)
                }
                .buttonStyle(.plain)
                .help("Clear link")
            }

            Button(action: submit) {
                Text(model.isDiscussMode ? "Send" : "Explain")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .frame(height: 36)
                    .background(
                        Capsule().fill(hasValidLink && canSubmitLink ? theme.accent : theme.muted.opacity(0.35))
                    )
            }
            .buttonStyle(.plain)
            .disabled(!canSubmitLink)
            .help(model.isDiscussMode ? "Send link to Discuss  Return" : "Explain this article in place  Return")
        }
        .frame(minWidth: 220, maxWidth: 340)
        .padding(.trailing, 2)
    }

    private func submit() {
        guard canSubmitLink else { return }
        submittedLink = true
        model.submitLink(link)
    }
}
