import AppKit
import SwiftUI

struct NativeTextEditor: NSViewRepresentable {
    @Binding var text: String
    var style: EditorStyle
    var isDictating = false
    var onUserEdit: () -> Void = {}
    var topChromeHeight: CGFloat = 0
    var bottomChromeHeight: CGFloat = 0

    func makeCoordinator() -> Coordinator { Coordinator(self) }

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
        NativeTextEditorActions.register(textView)
        scrollView.documentView = textView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? NativeTextView else { return }
        let coordinator = context.coordinator
        coordinator.parent = self
        updateDictationGrouping(textView, coordinator: coordinator)

        if textView.string != text {
            coordinator.isApplyingExternalChange = true
            textView.replaceAll(with: text)
            coordinator.isApplyingExternalChange = false
            textView.apply(style)
            let end = NSRange(location: textView.string.utf16.count, length: 0)
            textView.setSelectedRange(end)
            textView.scrollRangeToVisible(end)
        } else if coordinator.lastStyle != style {
            textView.apply(style)
        }

        coordinator.lastStyle = style
        textView.columnWidth = style.columnWidth
        let bottomScrollInset = max(96, bottomChromeHeight)
        scrollView.contentInsets = NSEdgeInsets(top: 0, left: 0, bottom: bottomScrollInset, right: 0)
        scrollView.scrollerInsets = NSEdgeInsets(top: 52, left: 0, bottom: max(90, bottomScrollInset - 6), right: 0)
        textView.updateCursorInsets(top: topChromeHeight, bottom: bottomChromeHeight)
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
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: NativeTextEditor
        var lastStyle: EditorStyle?
        var wasDictating = false
        var isApplyingExternalChange = false

        init(_ parent: NativeTextEditor) { self.parent = parent }

        func textDidChange(_ notification: Notification) {
            guard !isApplyingExternalChange, let textView = notification.object as? NSTextView else { return }
            parent.text = textView.string
            parent.onUserEdit()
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

private final class EditorScrollView: NSScrollView {
    override func layout() {
        super.layout()
        guard let textView = documentView as? NativeTextView else { return }
        textView.updateMinimumHeight(viewportHeight: contentSize.height)
    }
}

private final class NativeTextView: NSTextView {
    var columnWidth: CGFloat = 700 { didSet { updateHorizontalInset() } }
    private var topCursorInset: CGFloat = 0
    private var bottomCursorInset: CGFloat = 0

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        updateHorizontalInset()
    }

    func updateCursorInsets(top: CGFloat, bottom: CGFloat) {
        guard top != topCursorInset || bottom != bottomCursorInset else { return }
        topCursorInset = top
        bottomCursorInset = bottom
        window?.invalidateCursorRects(for: self)
    }

    func updateMinimumHeight(viewportHeight: CGFloat) {
        if abs(minSize.height - viewportHeight) > 0.5 {
            minSize = NSSize(width: 0, height: viewportHeight)
            needsLayout = true
        }
    }

    override func resetCursorRects() {
        var area = visibleRect
        area.origin.y += topCursorInset
        area.size.height -= topCursorInset + bottomCursorInset
        if area.height > 0 { addCursorRect(area, cursor: .iBeam) }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            NativeTextEditorActions.register(self)
            window?.makeFirstResponder(self)
        }
    }

    private func updateHorizontalInset() {
        let horizontal = max(28, (bounds.width - columnWidth) / 2)
        guard abs(textContainerInset.width - horizontal) > 0.5 else { return }
        textContainerInset = NSSize(width: horizontal, height: textContainerInset.height)
    }
}
