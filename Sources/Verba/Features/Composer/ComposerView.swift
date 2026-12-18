import AppKit
import SwiftUI

struct ComposerView: View {
    @ObservedObject var model: ComposerViewModel
    @ObservedObject var preferences: ComposerPreferences

    @State private var showSettings = false
    @State private var showHistory = false
    @State private var chromeVisible = true

    private var theme: ComposerTheme {
        preferences.theme
    }

    /// In focus mode the header and toolbar fade out while typing and return when the mouse moves.
    private var isChromeHidden: Bool {
        guard preferences.focusMode, !chromeVisible, !showSettings, !showHistory else { return false }
        if case .error = model.phase {
            return false
        }
        return !model.isRecording && !model.isBusy
    }

    /// How tall the controls floating at the bottom are right now, so the text cursor stays off them.
    private var bottomChromeHeight: CGFloat {
        let controls: CGFloat = model.hasContent ? 148 : 88
        var hasStatusCard = model.isPromptActive || model.isLinkActive || model.phase == .enhancing(.makeDiagram)
        if case .error = model.phase { hasStatusCard = true }
        return controls + (hasStatusCard ? 84 : 0)
    }

    private var editorStyle: EditorStyle {
        EditorStyle(
            font: preferences.font.nsFont(size: preferences.fontSize),
            textColor: theme.nsText,
            caretColor: theme.nsAccent,
            selectionColor: theme.nsAccent.withAlphaComponent(0.28),
            lineHeightMultiple: preferences.lineHeight,
            columnWidth: preferences.column.width
        )
    }

    var body: some View {
        ZStack {
            theme.background.ignoresSafeArea()
            writingEditor

            VStack(spacing: 0) {
                header
                Spacer(minLength: 0)
            }

            VStack(spacing: 12) {
                Spacer(minLength: 0)
                errorBanner
                promptCard
                linkCard
                diagramCard
                bottomControls
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 22)
            .opacity(isChromeHidden ? 0 : 1)
            .allowsHitTesting(!isChromeHidden)
        }
        .ignoresSafeArea()
        .frame(minWidth: 720, minHeight: 520)
        .preferredColorScheme(theme.isDark ? .dark : .light)
        .animation(.easeInOut(duration: 0.2), value: isChromeHidden)
        .animation(.snappy(duration: 0.25), value: model.phase)
        .animation(.snappy(duration: 0.25), value: model.hasContent)
        .onChange(of: model.text) { _, _ in
            if preferences.focusMode {
                chromeVisible = false
            }
        }
        .onContinuousHover { phase in
            if case .active = phase {
                chromeVisible = true
            }
        }
    }

    // MARK: - Editor

    private var writingEditor: some View {
        NativeTextEditor(
            text: $model.text,
            style: editorStyle,
            theme: theme,
            diagram: model.diagram,
            diagramRevision: model.diagramRevision,
            onDismissDiagram: { model.dismissDiagram() },
            isDictating: model.isRecording,
            onUserEdit: { model.exitMode() },
            topChromeHeight: isChromeHidden ? 0 : 52,
            bottomChromeHeight: isChromeHidden ? 0 : bottomChromeHeight
        )
        .overlay {
            if model.text.isEmpty, model.diagram == nil {
                EditorPlaceholder(
                    theme: theme,
                    fontSize: preferences.fontSize,
                    fontDesign: preferences.font.swiftUIDesign,
                    columnWidth: preferences.column.width,
                    isRecording: model.isRecording
                )
            }
        }
    }

    // MARK: - Bottom controls

    /// Always keeps one Ask button and an Explain link bar; text improvement tools appear once text is present.
    @ViewBuilder
    private var bottomControls: some View {
        if model.hasContent {
            ComposerDock(model: model, theme: theme)
                .transition(.move(edge: .bottom).combined(with: .opacity))
        }

        AskAndExplainBar(model: model, theme: theme)
    }

    // MARK: - Status cards

    @ViewBuilder
    private var promptCard: some View {
        if model.isPromptActive {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "sparkles")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(theme.accent)
                    .padding(.top, 2)

                VStack(alignment: .leading, spacing: 4) {
                    Text(model.isRecording ? "SAY YOUR PROMPT" : "THINKING")
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(1)
                        .foregroundStyle(theme.muted)
                    Text(model.promptText.isEmpty ? "Listening…" : model.promptText)
                        .font(.system(size: 14))
                        .foregroundStyle(model.promptText.isEmpty ? theme.muted : theme.text)
                        .lineLimit(4)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: 8)

                if model.isRecording {
                    Button { model.cancelPrompt() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 11, weight: .semibold))
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(DockButtonStyle(theme: theme))
                    .help("Cancel  Esc")
                } else {
                    ProgressView()
                        .controlSize(.small)
                        .frame(width: 28, height: 28)
                }
            }
            .floatingCard(theme: theme)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    @ViewBuilder
    private var linkCard: some View {
        if model.isLinkActive {
            ActivityCard(
                theme: theme,
                icon: "graduationcap",
                label: "LEARNING",
                message: model.linkStatus.isEmpty ? "Reading the page…" : model.linkStatus
            )
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    @ViewBuilder
    private var diagramCard: some View {
        if model.phase == .enhancing(.makeDiagram) {
            ActivityCard(
                theme: theme,
                icon: "rectangle.on.rectangle",
                label: "DIAGRAM",
                message: "Drawing whiteboard diagram…"
            )
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 10) {
            TextField("Untitled", text: $model.title)
                .textFieldStyle(.plain)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(theme.text)
                .frame(maxWidth: 240)

            Spacer(minLength: 12)

            Text(statsText)
                .font(.system(size: 11.5, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(theme.muted)
                .lineLimit(1)

            headerButton("History", icon: "clock.arrow.circlepath") { showHistory.toggle() }
                .popover(isPresented: $showHistory, arrowEdge: .bottom) {
                    ComposerHistoryView(model: model, theme: theme) { showHistory = false }
                }

            headerButton("Export as text  ⌘S", icon: "square.and.arrow.down") { model.exportDocument() }
                .keyboardShortcut("s", modifiers: .command)
                .disabled(model.text.isEmpty)

            headerButton("Appearance", icon: "textformat.size") { showSettings.toggle() }
                .popover(isPresented: $showSettings, arrowEdge: .bottom) {
                    ComposerSettingsView(preferences: preferences)
                }
        }
        .padding(.leading, 84)
        .padding(.trailing, 18)
        .frame(height: 52)
        .background(headerFade)
        .opacity(isChromeHidden ? 0 : 1)
        .allowsHitTesting(!isChromeHidden)
    }

    private var headerFade: some View {
        LinearGradient(
            colors: [theme.background, theme.background.opacity(0.85), theme.background.opacity(0)],
            startPoint: .top,
            endPoint: .bottom
        )
        .frame(height: 76)
        .frame(maxHeight: .infinity, alignment: .top)
        .allowsHitTesting(false)
    }

    private var statsText: String {
        let words = model.text.wordCount
        guard words > 0 else { return "0 words" }
        let noun = words == 1 ? "word" : "words"
        return "\(words) \(noun) · \(model.text.count) chars · \(model.text.readingMinutes) min read"
    }

    private func headerButton(_ help: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            DockLabel(title: help, icon: icon, showTitle: false)
        }
        .buttonStyle(DockButtonStyle(theme: theme))
        .help(help)
    }

    // MARK: - Errors

    @ViewBuilder
    private var errorBanner: some View {
        if case let .error(message) = model.phase {
            HStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(Color.composerWarning)

                Text(message)
                    .font(.system(size: 12.5))
                    .foregroundStyle(theme.text)
                    .lineLimit(2)

                Spacer(minLength: 8)

                if model.errorOpensSettings {
                    Button { model.openSpeechSettings() } label: {
                        Text("Settings")
                            .font(.system(size: 12, weight: .medium))
                            .padding(.horizontal, 10)
                            .frame(minHeight: 28)
                    }
                    .buttonStyle(DockButtonStyle(theme: theme))
                }

                Button { model.dismissError() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(DockButtonStyle(theme: theme))
                .help("Dismiss")
            }
            .floatingCard(theme: theme, verticalPadding: 8)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}
