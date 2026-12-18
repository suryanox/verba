import AppKit
import SwiftUI

struct NativeTextEditor: NSViewRepresentable {
    @Binding var text: String
    var style: EditorStyle
    var theme: ComposerTheme = .midnight
    var diagram: DiagramContent?
    var diagramRevision = 0
    var onDismissDiagram: () -> Void = {}
    /// While true, all programmatic text changes are merged into one undo step.
    var isDictating = false
    /// Called when the person types, pastes, or otherwise edits the text themselves.
    var onUserEdit: () -> Void = {}
    /// Height of the header and of the controls floating over the text, where the I-beam cursor should not show.
    var topChromeHeight: CGFloat = 0
    var bottomChromeHeight: CGFloat = 0

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = EditorScrollView()
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.borderType = .noBorder
        scrollView.autohidesScrollers = true
        scrollView.automaticallyAdjustsContentInsets = false
        scrollView.contentInsets = NSEdgeInsets(top: 0, left: 0, bottom: 96, right: 0)
        scrollView.scrollerInsets = NSEdgeInsets(top: 52, left: 0, bottom: 90, right: 0)

        let textView = NativeTextView()
        configure(textView, delegate: context.coordinator)
        textView.string = text
        textView.apply(style)
        textView.columnWidth = style.columnWidth
        context.coordinator.lastStyle = style
        context.coordinator.lastDiagramRevision = diagramRevision

        NativeTextEditorActions.register(textView)
        scrollView.documentView = textView
        textView.updateDiagram(diagram, theme: theme, onDismiss: onDismissDiagram, scrollToDiagram: false)
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? NativeTextView else { return }
        let coordinator = context.coordinator
        coordinator.parent = self

        updateDictationGrouping(textView, coordinator: coordinator)

        let diagramChanged = coordinator.lastDiagramRevision != diagramRevision
        coordinator.lastDiagramRevision = diagramRevision

        if textView.string != text {
            // Replace through the text system so the change lands on the undo stack.
            coordinator.isApplyingExternalChange = true
            textView.replaceAll(with: text)
            coordinator.isApplyingExternalChange = false

            textView.apply(style)
            let end = NSRange(location: textView.string.utf16.count, length: 0)
            textView.setSelectedRange(end)
            if !diagramChanged {
                textView.scrollRangeToVisible(end)
            }
        } else if coordinator.lastStyle != style {
            textView.apply(style)
        }

        coordinator.lastStyle = style
        textView.columnWidth = style.columnWidth
        let bottomScrollInset = max(96, bottomChromeHeight)
        scrollView.contentInsets = NSEdgeInsets(top: 0, left: 0, bottom: bottomScrollInset, right: 0)
        scrollView.scrollerInsets = NSEdgeInsets(top: 52, left: 0, bottom: max(90, bottomScrollInset - 6), right: 0)
        textView.updateCursorInsets(top: topChromeHeight, bottom: bottomChromeHeight)
        textView.updateDiagram(diagram, theme: theme, onDismiss: onDismissDiagram, scrollToDiagram: diagramChanged)
    }

    private func updateDictationGrouping(_ textView: NSTextView, coordinator: Coordinator) {
        guard coordinator.wasDictating != isDictating else { return }
        coordinator.wasDictating = isDictating
        guard let undoManager = textView.undoManager else { return }
        if isDictating {
            undoManager.groupsByEvent = false
            undoManager.beginUndoGrouping()
        } else {
            undoManager.endUndoGrouping()
            undoManager.groupsByEvent = true
        }
    }

    private func configure(_ textView: NativeTextView, delegate: NSTextViewDelegate) {
        textView.delegate = delegate
        textView.isRichText = false
        textView.importsGraphics = false
        textView.backgroundColor = .clear
        textView.drawsBackground = false
        textView.isEditable = true
        textView.isSelectable = true
        textView.allowsUndo = true
        textView.usesFindPanel = true
        textView.isContinuousSpellCheckingEnabled = true
        textView.isGrammarCheckingEnabled = true
        textView.isAutomaticSpellingCorrectionEnabled = true
        textView.isAutomaticQuoteSubstitutionEnabled = true
        textView.isAutomaticDashSubstitutionEnabled = true
        textView.isAutomaticTextReplacementEnabled = true
        textView.isAutomaticLinkDetectionEnabled = false
        textView.textContainerInset = NSSize(width: 28, height: 80)
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(
            width: CGFloat.greatestFiniteMagnitude,
            height: CGFloat.greatestFiniteMagnitude
        )
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: NativeTextEditor
        var lastStyle: EditorStyle?
        var lastDiagramRevision = 0
        var wasDictating = false
        var isApplyingExternalChange = false

        init(_ parent: NativeTextEditor) {
            self.parent = parent
        }

        func textDidChange(_ notification: Notification) {
            // Skip echoes of changes that came from the model, to avoid writing state during a view update.
            guard !isApplyingExternalChange, let textView = notification.object as? NativeTextView else { return }
            parent.text = textView.string
            parent.onUserEdit()
            textView.relayoutDiagram()
        }
    }
}

private extension NSTextView {
    func replaceAll(with newText: String) {
        let fullRange = NSRange(location: 0, length: (string as NSString).length)
        if shouldChangeText(in: fullRange, replacementString: newText) {
            textStorage?.replaceCharacters(in: fullRange, with: newText)
            didChangeText()
        } else {
            string = newText
        }
    }

    func apply(_ style: EditorStyle) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineHeightMultiple = style.lineHeightMultiple

        let attributes: [NSAttributedString.Key: Any] = [
            .font: style.font,
            .foregroundColor: style.textColor,
            .paragraphStyle: paragraph,
        ]

        insertionPointColor = style.caretColor
        defaultParagraphStyle = paragraph
        typingAttributes = attributes
        selectedTextAttributes = [.backgroundColor: style.selectionColor]

        if let storage = textStorage, storage.length > 0 {
            storage.addAttributes(attributes, range: NSRange(location: 0, length: storage.length))
        }
    }
}

/// Keeps the text view at least as tall as the visible area and any inline diagram so scrolling stays smooth.
private final class EditorScrollView: NSScrollView {
    override func layout() {
        super.layout()
        guard let textView = documentView as? NativeTextView else { return }
        textView.updateMinimumHeight(viewportHeight: contentSize.height)
    }
}

private final class NativeTextView: NSTextView {
    var columnWidth: CGFloat = 700 {
        didSet {
            updateHorizontalInset()
            relayoutDiagram()
        }
    }

    private var topCursorInset: CGFloat = 0
    private var bottomCursorInset: CGFloat = 0
    private var currentDiagram: DiagramContent?
    private var currentTheme: ComposerTheme = .midnight
    private var dismissDiagram: () -> Void = {}
    private var diagramHost: NSHostingView<InlineWhiteboardCard>?
    private var diagramFrame: NSRect = .zero

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        updateHorizontalInset()
        relayoutDiagram()
    }

    /// Keeps the text cursor (I-beam) away from the header and toolbar that float over the text.
    func updateCursorInsets(top: CGFloat, bottom: CGFloat) {
        guard top != topCursorInset || bottom != bottomCursorInset else { return }
        topCursorInset = top
        bottomCursorInset = bottom
        window?.invalidateCursorRects(for: self)
    }

    func updateDiagram(
        _ diagram: DiagramContent?,
        theme: ComposerTheme,
        onDismiss: @escaping () -> Void,
        scrollToDiagram: Bool
    ) {
        currentDiagram = diagram
        currentTheme = theme
        dismissDiagram = onDismiss

        guard diagram != nil else {
            if diagramHost != nil {
                diagramHost?.removeFromSuperview()
                diagramHost = nil
                diagramFrame = .zero
                updateMinimumHeight(viewportHeight: enclosingScrollView?.contentSize.height ?? 0)
                window?.invalidateCursorRects(for: self)
            }
            return
        }

        relayoutDiagram()

        if scrollToDiagram, diagramFrame != .zero {
            DispatchQueue.main.async { [weak self] in
                guard let self, self.diagramFrame != .zero else { return }
                self.scrollToVisible(self.diagramFrame.insetBy(dx: 0, dy: -24))
            }
        }
    }

    func relayoutDiagram() {
        guard let diagram = currentDiagram else { return }
        let boardWidth = min(columnWidth, max(320, bounds.width - 56))
        guard boardWidth > 0 else { return }

        let layout = WhiteboardLayout(content: diagram)
        let boardHeight = boardWidth * (layout.totalHeight / layout.boardSize.width)
        let cardHeight = boardHeight + 32
        let originX = max(28, (bounds.width - boardWidth) / 2)
        let originY = textBottomY() + 24

        let cardView = InlineWhiteboardCard(
            content: diagram,
            theme: currentTheme,
            width: boardWidth,
            onDismiss: dismissDiagram
        )

        let host: NSHostingView<InlineWhiteboardCard>
        if let existing = diagramHost {
            existing.rootView = cardView
            host = existing
        } else {
            let created = NSHostingView(rootView: cardView)
            addSubview(created)
            diagramHost = created
            host = created
        }

        let newFrame = NSRect(x: originX, y: originY, width: boardWidth, height: cardHeight)
        if host.frame != newFrame {
            host.frame = newFrame
        }
        if diagramFrame != newFrame {
            diagramFrame = newFrame
            window?.invalidateCursorRects(for: self)
        }
        updateMinimumHeight(viewportHeight: enclosingScrollView?.contentSize.height ?? 0)
    }

    func updateMinimumHeight(viewportHeight: CGFloat) {
        let diagramBottom = diagramFrame == .zero ? 0 : diagramFrame.maxY + 32
        let targetHeight = max(viewportHeight, diagramBottom)
        if abs(minSize.height - targetHeight) > 0.5 {
            minSize = NSSize(width: 0, height: targetHeight)
            needsLayout = true
        }
    }

    override func resetCursorRects() {
        var area = visibleRect
        area.origin.y += topCursorInset
        area.size.height -= topCursorInset + bottomCursorInset
        guard area.height > 0 else { return }

        if diagramFrame != .zero {
            let maxY = min(area.maxY, diagramFrame.minY)
            let textHeight = maxY - area.minY
            if textHeight > 0 {
                addCursorRect(NSRect(x: area.minX, y: area.minY, width: area.width, height: textHeight), cursor: .iBeam)
            }
            return
        }
        addCursorRect(area, cursor: .iBeam)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            NativeTextEditorActions.register(self)
            window?.makeFirstResponder(self)
            relayoutDiagram()
        }
    }

    private func textBottomY() -> CGFloat {
        let topInset = textContainerInset.height
        guard !string.isEmpty else { return topInset + 24 }
        if let textLayoutManager {
            textLayoutManager.ensureLayout(for: textLayoutManager.documentRange)
            let usage = textLayoutManager.usageBoundsForTextContainer
            return topInset + max(24, usage.maxY)
        }
        if let layoutManager, let container = textContainer {
            layoutManager.ensureLayout(for: container)
            let used = layoutManager.usedRect(for: container)
            return topInset + max(24, used.maxY)
        }
        return topInset + 24
    }

    /// Centers the text in a fixed-width reading column.
    private func updateHorizontalInset() {
        let horizontal = max(28, (bounds.width - columnWidth) / 2)
        guard abs(textContainerInset.width - horizontal) > 0.5 else { return }
        textContainerInset = NSSize(width: horizontal, height: textContainerInset.height)
    }
}
