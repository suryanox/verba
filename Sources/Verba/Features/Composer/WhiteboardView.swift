import AppKit
import SwiftUI

/// A plain, clean whiteboard diagram: title, summary, crisp connected step cards, and result.
struct WhiteboardView: View {
    let content: DiagramContent

    private static let boardFill = Color.white
    private static let boardBorder = Color(red: 0.86, green: 0.88, blue: 0.91)
    private static let primaryInk = Color(red: 0.11, green: 0.13, blue: 0.16)
    private static let secondaryInk = Color(red: 0.40, green: 0.44, blue: 0.51)

    var layout: WhiteboardLayout {
        WhiteboardLayout(content: content)
    }

    var body: some View {
        let size = layout.boardSize
        ZStack(alignment: .topLeading) {
            boardSurface(size)
            headerText
            connectors(size)

            ForEach(content.steps.indices, id: \.self) { index in
                stepCard(index)
            }

            ForEach(0 ..< max(content.steps.count - 1, 0), id: \.self) { index in
                edgeLabel(index)
            }

            if content.hasResult {
                resultCard
            }
        }
        .frame(width: size.width, height: layout.totalHeight, alignment: .topLeading)
    }

    // MARK: - Surface & Header

    private func boardSurface(_ size: CGSize) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return shape
            .fill(Self.boardFill)
            .overlay(shape.stroke(Self.boardBorder, lineWidth: 1))
            .frame(width: size.width, height: size.height)
    }

    @ViewBuilder
    private var headerText: some View {
        let title = layout.titleFrame
        let summary = layout.summaryFrame

        Text(content.title)
            .font(.system(size: 21, weight: .bold))
            .foregroundStyle(Self.primaryInk)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .frame(width: title.width, height: title.height, alignment: .leading)
            .position(x: title.midX, y: title.midY)

        if !content.summary.isEmpty {
            Text(content.summary)
                .font(.system(size: 13.5))
                .foregroundStyle(Self.secondaryInk)
                .lineLimit(2)
                .frame(width: summary.width, height: summary.height, alignment: .topLeading)
                .position(x: summary.midX, y: summary.midY)
        }

        Rectangle()
            .fill(Self.boardBorder)
            .frame(width: title.width, height: 1)
            .position(x: title.midX, y: WhiteboardLayout.headerHeight - 14)
    }

    // MARK: - Steps

    private func stepCard(_ index: Int) -> some View {
        let step = content.steps[index]
        let frame = layout.cardFrame(index)
        let accent = Marker.color(for: step.kind)
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text("\(index + 1)")
                    .font(.system(size: 11, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(accent)
                    .frame(width: 20, height: 20)
                    .background(accent.opacity(0.12), in: Circle())

                Spacer(minLength: 4)

                Image(systemName: step.icon)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(accent.opacity(0.85))
            }

            Text(step.name)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(Self.primaryInk)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity, alignment: .leading)

            if !step.caption.isEmpty {
                Text(step.caption)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Self.secondaryInk)
                    .lineLimit(3)
                    .minimumScaleFactor(0.85)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(width: frame.width, height: frame.height, alignment: .topLeading)
        .background(accent.opacity(0.03), in: shape)
        .background(Color.white, in: shape)
        .overlay(shape.stroke(accent.opacity(0.35), lineWidth: 1.25))
        .position(x: frame.midX, y: frame.midY)
    }

    @ViewBuilder
    private func edgeLabel(_ index: Int) -> some View {
        let label = content.steps[index].edgeLabel
        if !label.isEmpty {
            let isSameRow = layout.row(of: index) == layout.row(of: index + 1)
            Text(label)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(Self.secondaryInk)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Color.white, in: Capsule())
                .overlay(Capsule().stroke(Self.boardBorder, lineWidth: 1))
                .frame(maxWidth: isSameRow ? WhiteboardLayout.columnGap + 18 : 160)
                .position(layout.edgeMidpoint(from: index))
        }
    }

    // MARK: - Result

    private var resultCard: some View {
        let frame = layout.resultFrame
        let hasFindings = !content.findings.isEmpty
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)

        return HStack(alignment: .center, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Label("RESULT", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 10.5, weight: .semibold))
                    .tracking(1)
                    .foregroundStyle(Marker.green)

                Text(content.headline)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Self.primaryInk)
                    .lineLimit(3)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: hasFindings ? 300 : .infinity, alignment: .leading)

            if hasFindings {
                Rectangle()
                    .fill(Marker.green.opacity(0.25))
                    .frame(width: 1, height: frame.height - 36)

                VStack(alignment: .leading, spacing: 6) {
                    ForEach(content.findings.indices, id: \.self) { index in
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: "checkmark")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(Marker.green)
                                .padding(.top, 3)

                            Text(content.findings[index])
                                .font(.system(size: 12.5))
                                .foregroundStyle(Self.primaryInk)
                                .lineLimit(2)
                                .minimumScaleFactor(0.85)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .frame(width: frame.width, height: frame.height, alignment: .leading)
        .background(Marker.green.opacity(0.05), in: shape)
        .background(Color.white, in: shape)
        .overlay(shape.stroke(Marker.green.opacity(0.35), lineWidth: 1.25))
        .position(x: frame.midX, y: frame.midY)
    }
}

/// Inline whiteboard container embedded directly inside the document column.
struct InlineWhiteboardCard: View {
    let content: DiagramContent
    let theme: ComposerTheme
    let width: CGFloat
    let onDismiss: () -> Void

    @State private var copiedImage = false
    @State private var copiedMermaid = false

    var body: some View {
        let layout = WhiteboardLayout(content: content)
        let boardHeight = width * (layout.totalHeight / layout.boardSize.width)

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Label("Whiteboard", systemImage: "rectangle.on.rectangle")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(theme.muted)

                Spacer()

                actionButton(
                    copiedMermaid ? "Copied Mermaid" : "Mermaid",
                    icon: copiedMermaid ? "checkmark" : "chevron.left.forwardslash.chevron.right",
                    action: copyMermaid
                )
                .help("Copy as Mermaid flowchart")

                actionButton(
                    copiedImage ? "Copied" : "Copy image",
                    icon: copiedImage ? "checkmark" : "doc.on.doc",
                    action: copyImage
                )
                .help("Copy whiteboard image")

                actionButton("Save PNG", icon: "square.and.arrow.down", action: saveImage)
                    .help("Save whiteboard as PNG")

                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(theme.muted)
                        .frame(width: 24, height: 24)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help("Remove diagram")
            }

            WhiteboardView(content: content)
                .scaleEffect(width / layout.boardSize.width, anchor: .topLeading)
                .frame(width: width, height: boardHeight, alignment: .topLeading)
                .shadow(color: .black.opacity(theme.isDark ? 0.28 : 0.08), radius: 10, y: 4)
        }
        .frame(width: width, alignment: .leading)
    }

    private func actionButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10.5, weight: .medium))
                Text(title)
                    .font(.system(size: 11, weight: .medium))
            }
            .foregroundStyle(theme.muted)
            .padding(.horizontal, 8)
            .frame(height: 24)
            .background(theme.text.opacity(0.06), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func copyImage() {
        guard let image = renderBoardImage() else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([image])
        copiedImage = true
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            copiedImage = false
        }
    }

    private func saveImage() {
        guard let image = renderBoardImage() else { return }
        try? DocumentExporter.exportPNG(image: image, title: content.title)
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

    private func renderBoardImage() -> NSImage? {
        let renderer = ImageRenderer(content: WhiteboardView(content: content))
        renderer.scale = 2
        return renderer.nsImage
    }
}
