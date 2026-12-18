import AppKit

@MainActor
enum NativeTextEditorActions {
    private weak static var activeTextView: NSTextView?

    static func register(_ textView: NSTextView) {
        activeTextView = textView
    }

    static func undo() {
        guard let textView = activeTextView else { return }
        textView.window?.makeFirstResponder(textView)
        textView.undoManager?.undo()
    }

    static func redo() {
        guard let textView = activeTextView else { return }
        textView.window?.makeFirstResponder(textView)
        textView.undoManager?.redo()
    }
}

/// Everything the editor needs to draw itself. Compared by value (not object identity) so the editor
/// only restyles when something really changed. Restyling on every keystroke would disturb undo.
struct EditorStyle: Equatable {
    var font: NSFont
    var textColor: NSColor
    var caretColor: NSColor
    var selectionColor: NSColor
    var lineHeightMultiple: CGFloat
    var columnWidth: CGFloat

    static func == (lhs: EditorStyle, rhs: EditorStyle) -> Bool {
        lhs.signature == rhs.signature
    }

    private var signature: String {
        [
            font.fontName,
            String(format: "%.1f", font.pointSize),
            Self.rgba(textColor),
            Self.rgba(caretColor),
            Self.rgba(selectionColor),
            String(format: "%.2f", lineHeightMultiple),
            String(format: "%.0f", columnWidth),
        ].joined(separator: "|")
    }

    private static func rgba(_ color: NSColor) -> String {
        guard let rgb = color.usingColorSpace(.sRGB) else { return color.description }
        return String(
            format: "%.3f,%.3f,%.3f,%.3f",
            rgb.redComponent,
            rgb.greenComponent,
            rgb.blueComponent,
            rgb.alphaComponent
        )
    }
}
