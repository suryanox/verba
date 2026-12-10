import SwiftUI

/// A whiteboard that explains something at a glance: what it is, how it works step by step, and what came out.
/// The drawing is in WhiteboardDrawing.swift, and the boxes and arrows are marker strokes from Sketch.swift.
struct WhiteboardView: View {
    let content: DiagramContent

    let ink = StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round)
    let thin = StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round)

    var layout: WhiteboardLayout {
        WhiteboardLayout(content: content)
    }

    var body: some View {
        let size = layout.boardSize
        ZStack(alignment: .topLeading) {
            surface(size)
            sketches(size)
            icons(size)
            writing(size)
            tray(size)
        }
        .frame(width: size.width, height: layout.totalHeight, alignment: .topLeading)
    }

    // MARK: - The board

    private func surface(_ size: CGSize) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        let paper = LinearGradient(
            colors: [Color(white: 0.99), Color(red: 0.93, green: 0.94, blue: 0.92)],
            startPoint: .top,
            endPoint: .bottom
        )
        let frame = LinearGradient(
            colors: [Color(white: 0.87), Color(white: 0.62)],
            startPoint: .top,
            endPoint: .bottom
        )
        return shape
            .fill(paper)
            .overlay(shape.strokeBorder(frame, lineWidth: 8))
            .frame(width: size.width, height: size.height)
    }

    private func tray(_ size: CGSize) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(LinearGradient(
                    colors: [Color(white: 0.82), Color(white: 0.6)],
                    startPoint: .top,
                    endPoint: .bottom
                ))
                .frame(width: 270, height: 8)

            HStack(spacing: 8) {
                pen(Marker.blue)
                pen(Marker.red)
                pen(Marker.green)
                pen(Marker.ink)
                eraser
            }
            .offset(y: -8)
        }
        .position(x: size.width / 2, y: size.height + 5)
    }

    private func pen(_ color: Color) -> some View {
        HStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 2).fill(Color(white: 0.95)).frame(width: 8, height: 8)
            Capsule().fill(color).frame(width: 26, height: 8)
        }
        .shadow(color: .black.opacity(0.2), radius: 1, y: 1)
    }

    private var eraser: some View {
        RoundedRectangle(cornerRadius: 2)
            .fill(Color(white: 0.3))
            .frame(width: 30, height: 10)
            .overlay(alignment: .top) {
                RoundedRectangle(cornerRadius: 2).fill(Color(white: 0.7)).frame(height: 4)
            }
            .shadow(color: .black.opacity(0.2), radius: 1, y: 1)
    }

    // MARK: - Icons

    /// A simple picture for each step, tilted a little like it was drawn by hand, and a seal for the result.
    private func icons(_ size: CGSize) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(content.steps.indices, id: \.self) { index in
                let step = content.steps[index]
                let frame = layout.cardFrame(index)
                Image(systemName: step.icon)
                    .font(.system(size: 30, weight: .regular))
                    .foregroundStyle(Marker.color(for: step.kind))
                    .rotationEffect(.degrees(index.isMultiple(of: 2) ? -5 : 5))
                    .position(x: frame.midX, y: frame.minY + 46)
            }

            if content.hasResult {
                let frame = layout.resultFrame
                Image(systemName: "checkmark.seal")
                    .font(.system(size: 34, weight: .regular))
                    .foregroundStyle(Marker.green)
                    .rotationEffect(.degrees(-6))
                    .position(x: frame.minX + 46, y: frame.midY)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    // MARK: - Handwriting

    private func writing(_ size: CGSize) -> some View {
        ZStack(alignment: .topLeading) {
            headerText

            ForEach(content.steps.indices, id: \.self) { index in
                stepText(index)
            }

            ForEach(0 ..< max(content.steps.count - 1, 0), id: \.self) { index in
                edgeLabel(index)
            }

            if content.hasResult {
                resultText
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    @ViewBuilder
    private var headerText: some View {
        let title = layout.titleFrame
        let summary = layout.summaryFrame

        Text(content.title)
            .font(marker(31))
            .foregroundStyle(Marker.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .frame(width: title.width, alignment: .leading)
            .position(x: title.midX, y: title.midY)

        Text(content.summary)
            .font(marker(16, thin: true))
            .foregroundStyle(Marker.ink.opacity(0.75))
            .lineLimit(2)
            .frame(width: summary.width, height: summary.height, alignment: .topLeading)
            .position(x: summary.midX, y: summary.midY)
    }

    @ViewBuilder
    private func stepText(_ index: Int) -> some View {
        let step = content.steps[index]
        let frame = layout.cardFrame(index)

        Text(step.name)
            .font(marker(16))
            .foregroundStyle(Marker.ink)
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .minimumScaleFactor(0.8)
            .frame(width: frame.width - 20, height: 38)
            .position(x: frame.midX, y: frame.minY + 98)

        Text(step.caption)
            .font(marker(12.5, thin: true))
            .foregroundStyle(Marker.ink.opacity(0.7))
            .multilineTextAlignment(.center)
            .lineLimit(3)
            .minimumScaleFactor(0.85)
            .frame(width: frame.width - 24, height: 48)
            .position(x: frame.midX, y: frame.minY + 138)

        Text("\(index + 1)")
            .font(marker(13))
            .foregroundStyle(Marker.red)
            .position(x: frame.minX + 2, y: frame.minY + 2)
    }

    @ViewBuilder
    private func edgeLabel(_ index: Int) -> some View {
        let label = content.steps[index].edgeLabel
        if !label.isEmpty {
            Text(label)
                .font(marker(10.5, thin: true))
                .foregroundStyle(Marker.ink)
                .lineLimit(1)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Color(white: 0.985), in: Capsule())
                .overlay(Capsule().stroke(Marker.ink.opacity(0.35), lineWidth: 1))
                .position(layout.edgeMidpoint(from: index))
        }
    }

    @ViewBuilder
    private var resultText: some View {
        let frame = layout.resultFrame
        let hasFindings = !content.findings.isEmpty
        let headlineWidth = hasFindings ? CGFloat(290) : frame.width - 110

        Text("RESULT")
            .font(marker(12))
            .tracking(2)
            .foregroundStyle(Marker.green)
            .frame(width: headlineWidth, alignment: .leading)
            .position(x: frame.minX + 86 + headlineWidth / 2, y: frame.minY + 26)

        Text(content.headline)
            .font(marker(24))
            .foregroundStyle(Marker.ink)
            .lineLimit(3)
            .minimumScaleFactor(0.7)
            .frame(width: headlineWidth, height: 76, alignment: .topLeading)
            .position(x: frame.minX + 86 + headlineWidth / 2, y: frame.midY + 14)

        ForEach(content.findings.indices, id: \.self) { index in
            Text(content.findings[index])
                .font(marker(14.5))
                .foregroundStyle(Marker.ink)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .frame(width: frame.width - 450, height: 30, alignment: .leading)
                .position(x: frame.minX + 430 + (frame.width - 450) / 2, y: frame.minY + 30 + CGFloat(index) * 32)
        }
    }

    /// Marker Felt ships with macOS. If it is ever missing, SwiftUI falls back to the system font.
    func marker(_ size: CGFloat, thin: Bool = false) -> Font {
        .custom(thin ? "MarkerFelt-Thin" : "MarkerFelt-Wide", size: size)
    }
}
