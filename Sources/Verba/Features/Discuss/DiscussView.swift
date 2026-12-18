import SwiftUI

struct DiscussView: View {
    @ObservedObject var model: ComposerViewModel
    @ObservedObject var preferences: ComposerPreferences
    let bottomChromeHeight: CGFloat

    @State private var copiedTurnID: UUID?
    @State private var addedTurnID: UUID?

    private var theme: ComposerTheme {
        preferences.theme
    }

    private var isEmptyThread: Bool {
        model.discussion.isEmpty && !model.isRecording
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if isEmptyThread {
                        emptyState
                    } else {
                        ForEach(model.discussion) { turn in
                            turnView(turn)
                        }

                        if let diagram = model.diagram {
                            InlineWhiteboardCard(
                                content: diagram,
                                theme: theme,
                                width: min(preferences.column.width, 640),
                                onDismiss: { model.dismissDiagram() }
                            )
                        }

                        if model.phase == .enhancing(.discuss) {
                            researchCard
                        } else if model.isRecording {
                            listeningCard
                        } else if model.canRetryDiscussion {
                            retryRow
                        }
                    }

                    Color.clear
                        .frame(height: 1)
                        .id("discuss-bottom")
                }
                .frame(maxWidth: preferences.column.width, alignment: .leading)
                .padding(.horizontal, 28)
                .padding(.top, 80)
                .padding(.bottom, bottomChromeHeight + 24)
                .frame(maxWidth: .infinity)
            }
            .onChange(of: model.discussion.count) { _, _ in
                scrollToBottom(proxy)
            }
            .onChange(of: model.discussDraftText) { _, _ in
                scrollToBottom(proxy)
            }
            .onChange(of: model.phase) { _, _ in
                scrollToBottom(proxy)
            }
            .onChange(of: model.isRecording) { _, _ in
                scrollToBottom(proxy)
            }
            .onChange(of: model.diagramRevision) { _, _ in
                scrollToBottom(proxy)
            }
        }
    }

    private func scrollToBottom(_ proxy: ScrollViewProxy) {
        withAnimation(.easeOut(duration: 0.2)) {
            proxy.scrollTo("discuss-bottom", anchor: .bottom)
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Discuss with Verba")
                .font(.system(size: preferences.fontSize + 3, design: preferences.font.swiftUIDesign))
                .foregroundStyle(theme.muted.opacity(0.85))

            Text(
                "Speak with ⌥Space or click Speak below. Verba researches first, replies in clear text, "
                    + "and remembers your conversation for follow-ups."
            )
            .font(.system(size: 14))
                .foregroundStyle(theme.muted.opacity(0.68))
                .lineSpacing(4)

            HStack(spacing: 8) {
                badge("Voice & link input", icon: "waveform")
                badge("Researches first", icon: "magnifyingglass")
                badge("Full history", icon: "bubble.left.and.bubble.right")
            }
            .padding(.top, 4)
        }
        .padding(.leading, 5)
    }

    private func badge(_ title: String, icon: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 10.5, weight: .semibold))
            Text(title)
                .font(.system(size: 11.5, weight: .medium))
        }
        .foregroundStyle(theme.muted)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(theme.surface, in: Capsule())
        .overlay(Capsule().stroke(theme.border))
    }

    @ViewBuilder
    private func turnView(_ turn: DiscussionTurn) -> some View {
        switch turn.role {
        case .user:
            userBubble(turn.text)
        case .assistant:
            assistantCard(turn)
        }
    }

    private func userBubble(_ text: String) -> some View {
        let isLink = !text.contains(where: \.isWhitespace) && ArticleURL.parse(text) != nil
        return HStack {
            Spacer(minLength: 48)
            VStack(alignment: .trailing, spacing: 5) {
                Label("YOU", systemImage: isLink ? "link" : "mic.fill")
                    .font(.system(size: 9.5, weight: .semibold))
                    .tracking(1)
                    .foregroundStyle(theme.muted)

                Text(text)
                    .font(.system(size: max(14, preferences.fontSize - 2), design: preferences.font.swiftUIDesign))
                    .foregroundStyle(theme.text)
                    .lineSpacing(max(3, (preferences.lineHeight - 1) * 10))
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(theme.accent.opacity(theme.isDark ? 0.22 : 0.12), in: bubbleShape)
                    .overlay(bubbleShape.stroke(theme.accent.opacity(0.28)))
            }
        }
    }

    private func assistantCard(_ turn: DiscussionTurn) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            assistantHeader(turn)

            Text(turn.text)
                .font(.system(size: preferences.fontSize, design: preferences.font.swiftUIDesign))
                .foregroundStyle(theme.text)
                .lineSpacing(max(4, (preferences.lineHeight - 1) * preferences.fontSize))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)

            if let note = turn.note {
                Label(note, systemImage: "info.circle")
                    .font(.system(size: 11.5))
                    .foregroundStyle(theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !turn.sources.isEmpty {
                sourcesRow(turn.sources)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.surface, in: cardShape)
        .overlay(cardShape.stroke(theme.border))
    }

    private func assistantHeader(_ turn: DiscussionTurn) -> some View {
        HStack(spacing: 8) {
            Label("VERBA", systemImage: "bubble.left.and.bubble.right")
                .font(.system(size: 10, weight: .semibold))
                .tracking(1)
                .foregroundStyle(theme.accent)

            Spacer()

            Button {
                model.copyDiscussionTurn(turn)
                copiedTurnID = turn.id
                Task {
                    try? await Task.sleep(for: .seconds(1.5))
                    if copiedTurnID == turn.id { copiedTurnID = nil }
                }
            } label: {
                Image(systemName: copiedTurnID == turn.id ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 11, weight: .medium))
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(DockButtonStyle(theme: theme))
            .help("Copy reply")

            Button {
                model.appendDiscussionTurnToDraft(turn)
                addedTurnID = turn.id
                Task {
                    try? await Task.sleep(for: .seconds(1.5))
                    if addedTurnID == turn.id { addedTurnID = nil }
                }
            } label: {
                Image(systemName: addedTurnID == turn.id ? "checkmark" : "plus.square.on.square")
                    .font(.system(size: 11, weight: .medium))
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(DockButtonStyle(theme: theme))
            .help("Add reply to Write draft")

            Button {
                model.visualize(turn.text, fallbackTitle: "Discussion Diagram")
            } label: {
                Image(systemName: "pencil.and.scribble")
                    .font(.system(size: 11, weight: .medium))
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(DockButtonStyle(theme: theme))
            .disabled(model.isBusy || model.isRecording)
            .help("Draw a whiteboard & Mermaid diagram from this reply")
        }
    }

    private func sourcesRow(_ sources: [ResearchSource]) -> some View {
        HStack(spacing: 8) {
            Text("LOOKED AT")
                .font(.system(size: 9.5, weight: .semibold))
                .tracking(1)
                .foregroundStyle(theme.muted)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(sources) { source in
                        sourceLink(source)
                    }
                }
            }
        }
    }

    private func sourceLink(_ source: ResearchSource) -> some View {
        Link(destination: source.url) {
            HStack(spacing: 4) {
                Image(systemName: "link")
                    .font(.system(size: 9.5, weight: .semibold))
                Text(source.title)
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(theme.muted)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(theme.text.opacity(0.05), in: Capsule())
            .overlay(Capsule().stroke(theme.border))
        }
        .help(source.url.absoluteString)
    }

    private var listeningCard: some View {
        HStack(alignment: .top, spacing: 12) {
            WaveformView(color: theme.accent)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 4) {
                Text("LISTENING")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1)
                    .foregroundStyle(theme.muted)

                Text(model.discussDraftText.isEmpty ? "Speak now…" : model.discussDraftText)
                    .font(.system(size: 14))
                    .foregroundStyle(model.discussDraftText.isEmpty ? theme.muted : theme.text)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)
        }
        .padding(14)
        .background(theme.surface, in: cardShape)
        .overlay(cardShape.stroke(theme.accent.opacity(0.35)))
    }

    private var retryRow: some View {
        HStack(spacing: 10) {
            Image(systemName: "arrow.clockwise")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.composerWarning)

            Text("Verba couldn't answer that one.")
                .font(.system(size: 13))
                .foregroundStyle(theme.muted)

            Spacer(minLength: 8)

            Button { model.retryDiscussion() } label: {
                Text("Try again")
                    .font(.system(size: 12, weight: .semibold))
                    .padding(.horizontal, 12)
                    .frame(minHeight: 28)
            }
            .buttonStyle(DockButtonStyle(theme: theme))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(theme.surface, in: cardShape)
        .overlay(cardShape.stroke(theme.border))
    }

    private var researchCard: some View {
        ActivityCard(
            theme: theme,
            icon: "magnifyingglass",
            label: "RESEARCH & THINKING",
            message: model.discussStatus.isEmpty ? "Researching…" : model.discussStatus
        )
    }

    private var bubbleShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
    }

    private var cardShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
    }
}
