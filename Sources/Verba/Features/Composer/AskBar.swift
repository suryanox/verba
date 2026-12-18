import SwiftUI

/// The primary bottom bar: one Ask button and a link field to explain any article inline.
struct AskAndExplainBar: View {
    @ObservedObject var model: ComposerViewModel
    let theme: ComposerTheme

    @State private var link = ""

    private var trimmedLink: String {
        link.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var hasValidLink: Bool {
        ArticleURL.parse(link) != nil
    }

    private var canExplain: Bool {
        !trimmedLink.isEmpty && !model.isBusy && !model.isRecording
    }

    var body: some View {
        DockGroup(theme: theme) {
            DictationButton(model: model, theme: theme, showTitle: true)

            DockDivider(theme: theme)

            HStack(spacing: 8) {
                Image(systemName: "link")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(theme.muted)
                    .padding(.leading, 4)

                TextField("Paste a link to explain…", text: $link)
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
                    Text("Explain")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .frame(height: 36)
                        .background(
                            Capsule().fill(hasValidLink && canExplain ? theme.accent : theme.muted.opacity(0.35))
                        )
                }
                .buttonStyle(.plain)
                .disabled(!canExplain)
                .help("Explain this article in place  Return")
            }
            .frame(minWidth: 260, maxWidth: 380)
            .padding(.trailing, 2)
        }
        .onChange(of: model.isLinkActive) { wasActive, isActive in
            if wasActive, !isActive, model.phase == .ready {
                link = ""
            }
        }
    }

    private func submit() {
        guard canExplain else { return }
        model.explainLink(link)
    }
}
