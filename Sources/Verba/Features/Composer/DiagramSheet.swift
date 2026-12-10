import AppKit
import SwiftUI

/// Shows the whiteboard large over the window, so you can take in the explanation without reading the text.
struct DiagramSheet: View {
    let content: DiagramContent
    let theme: ComposerTheme
    let onClose: () -> Void

    @State private var copiedImage = false
    @State private var copiedMermaid = false

    var body: some View {
        let layout = WhiteboardLayout(content: content)

        VStack(spacing: 14) {
            HStack(spacing: 8) {
                Label("Diagram", systemImage: "pencil.and.scribble")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(theme.text)

                Spacer()

                Button(action: copyMermaid) {
                    DockLabel(
                        title: copiedMermaid ? "Copied Mermaid" : "Copy Mermaid",
                        icon: copiedMermaid ? "checkmark" : "chevron.left.forwardslash.chevron.right",
                        showTitle: true
                    )
                }
                .buttonStyle(DockButtonStyle(theme: theme))
                .help("Copy as a Mermaid flowchart for docs, GitHub PRs, or Notion")

                Button(action: copyImage) {
                    DockLabel(
                        title: copiedImage ? "Copied" : "Copy image",
                        icon: copiedImage ? "checkmark" : "doc.on.doc",
                        showTitle: true
                    )
                }
                .buttonStyle(DockButtonStyle(theme: theme))
                .help("Copy the whiteboard as a picture you can paste anywhere")

                Button(action: onClose) {
                    DockLabel(title: "Done", icon: "xmark", showTitle: true)
                }
                .buttonStyle(DockButtonStyle(theme: theme))
                .keyboardShortcut(.cancelAction)
                .help("Close  Esc")
            }

            GeometryReader { proxy in
                WhiteboardView(content: content)
                    .scaleEffect(proxy.size.width / layout.boardSize.width, anchor: .topLeading)
            }
            .aspectRatio(layout.boardSize.width / layout.totalHeight, contentMode: .fit)
            .frame(maxWidth: 900, maxHeight: 620)
            .shadow(color: .black.opacity(theme.isDark ? 0.5 : 0.18), radius: 18, y: 8)
        }
        .padding(20)
        .frame(minWidth: 640, idealWidth: 940)
        .background(theme.background)
        .preferredColorScheme(theme.isDark ? .dark : .light)
    }

    /// Renders the board at 2x and puts it on the clipboard.
    private func copyImage() {
        let renderer = ImageRenderer(content: WhiteboardView(content: content))
        renderer.scale = 2
        guard let image = renderer.nsImage else { return }

        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([image])
        copiedImage = true

        Task {
            try? await Task.sleep(for: .seconds(1.5))
            copiedImage = false
        }
    }

    private func copyMermaid() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(content.mermaid, forType: .string)
        copiedMermaid = true

        Task {
            try? await Task.sleep(for: .seconds(1.5))
            copiedMermaid = false
        }
    }
}
