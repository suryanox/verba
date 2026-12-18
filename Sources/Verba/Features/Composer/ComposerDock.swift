import SwiftUI

/// A rounded capsule holding one group of related controls.
struct DockGroup<Content: View>: View {
    let theme: ComposerTheme
    let caption: String?
    let content: Content

    init(theme: ComposerTheme, caption: String? = nil, @ViewBuilder content: () -> Content) {
        self.theme = theme
        self.caption = caption
        self.content = content()
    }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 2) {
                content
            }
            .padding(.horizontal, 6)
            .frame(height: 52)
            .background(theme.surface, in: Capsule())
            .overlay(Capsule().stroke(theme.border))
            .shadow(color: .black.opacity(theme.isDark ? 0.4 : 0.1), radius: 20, y: 8)

            if let caption {
                Text(caption.uppercased())
                    .font(.system(size: 9, weight: .semibold))
                    .tracking(1)
                    .foregroundStyle(theme.muted.opacity(0.85))
            }
        }
    }
}

/// A thin vertical rule between clusters of controls inside one dock capsule.
struct DockDivider: View {
    let theme: ComposerTheme

    var body: some View {
        Rectangle()
            .fill(theme.border)
            .frame(width: 1, height: 22)
            .padding(.horizontal, 6)
    }
}

/// Writing tools shown only once the textbox has text: improve, diagram, undo/redo, copy, and clear.
struct ComposerDock: View {
    @ObservedObject var model: ComposerViewModel
    let theme: ComposerTheme

    var body: some View {
        ViewThatFits(in: .horizontal) {
            row(showLabels: true)
            row(showLabels: false)
        }
    }

    private func row(showLabels: Bool) -> some View {
        DockGroup(theme: theme) {
            improvements(showLabels: showLabels)
            DockDivider(theme: theme)
            management
        }
    }

    // MARK: - Improve

    private var isWritingToolDisabled: Bool {
        !model.hasContent || model.isBusy || model.isRecording
    }

    @ViewBuilder
    private func improvements(showLabels: Bool) -> some View {
        polishButton(
            "Fix",
            icon: "text.badge.checkmark",
            action: .improveGrammar,
            key: "1",
            showLabels: showLabels
        )
        polishButton("Polish", icon: "sparkles", action: .professionalize, key: "2", showLabels: showLabels)
        polishButton(
            "Shorten",
            icon: "arrow.down.right.and.arrow.up.left",
            action: .makeConcise,
            key: "3",
            showLabels: showLabels
        )
        toneMenu(showLabels: showLabels)
        Button {
            let fallback = model.title.trimmingCharacters(in: .whitespacesAndNewlines)
            model.visualize(model.text, fallbackTitle: fallback.isEmpty ? "Diagram" : fallback)
        } label: {
            DockLabel(
                title: "Diagram",
                icon: "rectangle.on.rectangle",
                showTitle: showLabels,
                isBusy: model.phase == .enhancing(.makeDiagram)
            )
        }
        .buttonStyle(DockButtonStyle(theme: theme))
        .disabled(isWritingToolDisabled)
        .help("Draw a plain whiteboard diagram in place")
    }

    private func polishButton(
        _ title: String,
        icon: String,
        action: WritingAction,
        key: KeyEquivalent,
        showLabels: Bool
    ) -> some View {
        Button {
            model.apply(action)
        } label: {
            DockLabel(title: title, icon: icon, showTitle: showLabels, isBusy: model.phase == .enhancing(action))
        }
        .buttonStyle(DockButtonStyle(theme: theme))
        .keyboardShortcut(key, modifiers: .command)
        .disabled(isWritingToolDisabled)
        .help("\(title)  ⌘\(String(key.character))")
    }

    private func toneMenu(showLabels: Bool) -> some View {
        Menu {
            ForEach(ComposerViewModel.tones, id: \.self) { tone in
                Button(tone) { model.apply(.changeTone(tone)) }
            }
        } label: {
            DockLabel(title: "Tone", icon: "theatermasks", showTitle: showLabels, isBusy: isToneBusy)
                .modifier(DockHover(theme: theme))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .disabled(isWritingToolDisabled)
        .help("Change tone")
    }

    private var isToneBusy: Bool {
        if case .enhancing(.changeTone) = model.phase {
            return true
        }
        return false
    }

    // MARK: - Manage

    @ViewBuilder
    private var management: some View {
        iconButton("Undo  ⌘Z", icon: "arrow.uturn.backward") { NativeTextEditorActions.undo() }
        iconButton("Redo  ⇧⌘Z", icon: "arrow.uturn.forward") { NativeTextEditorActions.redo() }

        iconButton("Copy all  ⇧⌘C", icon: model.hasCopied ? "checkmark" : "doc.on.doc") { model.copyText() }
            .keyboardShortcut("c", modifiers: [.command, .shift])
            .disabled(model.text.isEmpty)

        iconButton("Clear  ⇧⌘⌫", icon: "trash") { model.clear() }
            .keyboardShortcut(.delete, modifiers: [.command, .shift])
            .disabled(model.text.isEmpty || model.isBusy)
    }

    private func iconButton(_ help: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            DockLabel(title: help, icon: icon, showTitle: false)
        }
        .buttonStyle(DockButtonStyle(theme: theme))
        .help(help)
    }
}

/// Primary voice button for Ask AI, plus an inline cancel button when listening.
struct DictationButton: View {
    @ObservedObject var model: ComposerViewModel
    let theme: ComposerTheme
    var showTitle = true

    var body: some View {
        HStack(spacing: 4) {
            Button(action: model.toggleAsk) {
                HStack(spacing: 8) {
                    if case let .recording(startedAt) = model.phase {
                        WaveformView(color: .white)
                        timer(since: startedAt)
                        Text("Send")
                            .font(.system(size: 12.5, weight: .semibold))
                    } else {
                        Image(systemName: "sparkles")
                            .font(.system(size: 13.5, weight: .semibold))
                        if showTitle {
                            Text("Ask")
                                .font(.system(size: 12.5, weight: .semibold))
                        }
                    }
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .frame(minWidth: 44, minHeight: 38)
                .background(Capsule().fill(model.isRecording ? Color.composerRecording : theme.accent))
                .overlay {
                    if model.isRecording {
                        Capsule().stroke(Color.composerRecording.opacity(0.35), lineWidth: 4)
                    }
                }
                .opacity(model.isBusy ? 0.5 : 1)
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.space, modifiers: .option)
            .disabled(model.isBusy)
            .help(model.isRecording ? "Send prompt  ⌥Space" : "Ask AI by voice  ⌥Space")

            if model.isRecording {
                Button { model.cancelPrompt() } label: {
                    DockLabel(title: "Cancel", icon: "xmark", showTitle: false)
                }
                .buttonStyle(DockButtonStyle(theme: theme))
                .keyboardShortcut(.cancelAction)
                .help("Cancel  Esc")
            }
        }
    }

    private func timer(since startedAt: Date) -> some View {
        TimelineView(.periodic(from: startedAt, by: 1)) { context in
            let seconds = max(0, Int(context.date.timeIntervalSince(startedAt)))
            Text(String(format: "%d:%02d", seconds / 60, seconds % 60))
                .font(.system(size: 12.5, weight: .medium))
                .monospacedDigit()
        }
    }
}
