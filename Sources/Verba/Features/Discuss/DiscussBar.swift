import SwiftUI

/// Discuss mode: voice-only input with optional draft context and a way to reset the conversation.
struct DiscussBar: View {
    @ObservedObject var model: ComposerViewModel
    let theme: ComposerTheme

    var body: some View {
        DockGroup(theme: theme, caption: "Voice only") {
            DictationButton(model: model, theme: theme, showTitle: true)

            if model.isRecording {
                Button { model.cancelPrompt() } label: {
                    DockLabel(title: "Cancel", icon: "xmark", showTitle: false)
                }
                .buttonStyle(DockButtonStyle(theme: theme))
                .keyboardShortcut(.cancelAction)
                .help("Cancel  Esc")
            } else {
                webToggle
                if model.hasContent {
                    draftToggle
                }
                if !model.discussion.isEmpty {
                    Button { model.clearDiscussion() } label: {
                        DockLabel(title: "New", icon: "arrow.counterclockwise", showTitle: true)
                    }
                    .buttonStyle(DockButtonStyle(theme: theme))
                    .disabled(model.isBusy)
                    .help("Start a new discussion")
                }
            }
        }
    }

    /// Lets people stay fully offline. When on, the topic keywords Verba picks are sent to Wikipedia and DuckDuckGo.
    private var webToggle: some View {
        Button {
            model.webResearchEnabled.toggle()
        } label: {
            DockLabel(
                title: "Web",
                icon: model.webResearchEnabled ? "globe" : "wifi.slash",
                showTitle: true
            )
            .foregroundStyle(model.webResearchEnabled ? theme.accent : theme.text.opacity(0.88))
        }
        .buttonStyle(DockButtonStyle(theme: theme))
        .disabled(model.isBusy)
        .help(
            model.webResearchEnabled
                ? "Web research is on: topic keywords go to Wikipedia and DuckDuckGo. Click to stay offline."
                : "Web research is off. Verba answers from your conversation only. Click to turn it on."
        )
    }

    private var draftToggle: some View {
        Button {
            model.includeDraftInDiscussion.toggle()
        } label: {
            DockLabel(title: "Draft", icon: "doc.text", showTitle: true)
                .foregroundStyle(model.includeDraftInDiscussion ? theme.accent : theme.text.opacity(0.88))
        }
        .buttonStyle(DockButtonStyle(theme: theme))
        .disabled(model.isBusy)
        .help(
            model.includeDraftInDiscussion
                ? "Draft is shared with Verba in this discussion"
                : "Include your Write draft as discussion context"
        )
    }
}
