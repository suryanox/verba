import SwiftUI

/// The marker strokes on the board. The writing and icons are drawn separately in WhiteboardView.
extension WhiteboardView {
    func sketches(_ size: CGSize) -> some View {
        Canvas { context, _ in
            drawSmudges(&context)
            drawTitleUnderline(&context)
            drawCards(&context)
            drawArrows(&context)
            drawResult(&context)
        }
        .frame(width: size.width, height: size.height)
    }

    /// Faint streaks, like marker that was never fully wiped off.
    private func drawSmudges(_ context: inout GraphicsContext) {
        let board = layout.boardSize
        func spot(_ horizontal: CGFloat, _ vertical: CGFloat) -> CGPoint {
            CGPoint(x: board.width * horizontal, y: board.height * vertical)
        }

        let streaks: [(start: CGPoint, end: CGPoint)] = [
            (spot(0.12, 0.62), spot(0.34, 0.55)),
            (spot(0.66, 0.1), spot(0.9, 0.17)),
            (spot(0.45, 0.93), spot(0.75, 0.9))
        ]
        let smudge = StrokeStyle(lineWidth: 24, lineCap: .round)
        for (index, streak) in streaks.enumerated() {
            let path = Sketch.line(from: streak.start, to: streak.end, wobble: 6, seed: 200 + index)
            context.stroke(path, with: .color(Color.gray.opacity(0.07)), style: smudge)
        }
    }

    private func drawTitleUnderline(_ context: inout GraphicsContext) {
        let title = layout.titleFrame
        let length = CGFloat(min(max(content.title.count, 8), 34)) * 15
        let first = Sketch.line(
            from: CGPoint(x: title.minX, y: title.maxY + 6),
            to: CGPoint(x: title.minX + length, y: title.maxY + 5),
            wobble: 3,
            seed: 90
        )
        let second = Sketch.line(
            from: CGPoint(x: title.minX + 14, y: title.maxY + 11),
            to: CGPoint(x: title.minX + length * 0.78, y: title.maxY + 10),
            wobble: 3,
            seed: 91
        )
        context.stroke(first, with: .color(Marker.green), style: ink)
        context.stroke(second, with: .color(Marker.green.opacity(0.65)), style: thin)
    }

    private func drawCards(_ context: inout GraphicsContext) {
        for index in content.steps.indices {
            let step = content.steps[index]
            let frame = layout.cardFrame(index)
            let accent = Marker.color(for: step.kind)

            context.stroke(Sketch.rectangle(frame, seed: index * 3), with: .color(accent), style: ink)
            context.stroke(
                Sketch.rectangle(frame.insetBy(dx: 2, dy: 2), seed: index * 3 + 1),
                with: .color(accent.opacity(0.45)),
                style: thin
            )

            drawKindAccent(step.kind, frame: frame, color: accent, seed: index, into: &context)

            // A loose circle around the icon, like it was highlighted.
            let iconCenter = CGPoint(x: frame.midX, y: frame.minY + 46)
            context.stroke(
                Sketch.circle(center: iconCenter, radius: 31, seed: 120 + index),
                with: .color(accent.opacity(0.55)),
                style: thin
            )

            // A red number circled in the corner, over a patch of clean board so the box lines don't show through.
            let badge = CGPoint(x: frame.minX + 2, y: frame.minY + 2)
            let patch = CGRect(x: badge.x - 12, y: badge.y - 12, width: 24, height: 24)
            context.fill(Path(ellipseIn: patch), with: .color(Color(white: 0.985)))
            let circle = Sketch.circle(center: badge, radius: 12, seed: 40 + index)
            context.stroke(circle, with: .color(Marker.red), style: ink)
        }
    }

    private func drawKindAccent(
        _ kind: DiagramStepKind,
        frame: CGRect,
        color: Color,
        seed: Int,
        into context: inout GraphicsContext
    ) {
        switch kind {
        case .storage:
            let cap = Sketch.line(
                from: CGPoint(x: frame.minX + 10, y: frame.minY + 11),
                to: CGPoint(x: frame.maxX - 10, y: frame.minY + 11),
                wobble: 2,
                seed: 240 + seed
            )
            context.stroke(cap, with: .color(color.opacity(0.6)), style: thin)
        case .decision:
            let center = CGPoint(x: frame.maxX - 14, y: frame.minY + 14)
            var diamond = Path()
            diamond.move(to: CGPoint(x: center.x, y: center.y - 6))
            diamond.addLine(to: CGPoint(x: center.x + 6, y: center.y))
            diamond.addLine(to: CGPoint(x: center.x, y: center.y + 6))
            diamond.addLine(to: CGPoint(x: center.x - 6, y: center.y))
            diamond.closeSubpath()
            context.stroke(diamond, with: .color(color), style: thin)
        case .trigger, .process, .network, .output:
            break
        }
    }

    private func drawArrows(_ context: inout GraphicsContext) {
        for index in 0..<max(content.steps.count - 1, 0) {
            let from = layout.cardFrame(index)
            let target = layout.cardFrame(index + 1)
            let path: Path
            if layout.row(of: index) == layout.row(of: index + 1) {
                path = Sketch.arrow(
                    from: CGPoint(x: from.maxX + 7, y: from.minY + 46),
                    to: CGPoint(x: target.minX - 9, y: target.minY + 46),
                    seed: 60 + index
                )
            } else {
                path = Sketch.curvedArrow(
                    from: CGPoint(x: from.midX, y: from.maxY + 7),
                    to: CGPoint(x: target.midX, y: target.minY - 9),
                    bend: 36,
                    seed: 60 + index
                )
            }
            context.stroke(path, with: .color(Marker.ink), style: ink)
        }

        // From the last step down to the result.
        if content.hasResult, let last = content.steps.indices.last {
            let from = layout.cardFrame(last)
            let path = Sketch.arrow(
                from: CGPoint(x: from.midX, y: from.maxY + 7),
                to: CGPoint(x: from.midX, y: layout.resultFrame.minY - 9),
                seed: 80
            )
            context.stroke(path, with: .color(Marker.ink), style: ink)
        }
    }

    private func drawResult(_ context: inout GraphicsContext) {
        guard content.hasResult else { return }
        let frame = layout.resultFrame

        context.stroke(Sketch.rectangle(frame, seed: 300), with: .color(Marker.green), style: ink)
        context.stroke(
            Sketch.rectangle(frame.insetBy(dx: 2, dy: 2), seed: 301),
            with: .color(Marker.green.opacity(0.45)),
            style: thin
        )

        let seal = Sketch.circle(center: CGPoint(x: frame.minX + 46, y: frame.midY), radius: 29, seed: 302)
        context.stroke(seal, with: .color(Marker.green.opacity(0.55)), style: thin)

        guard !content.findings.isEmpty else { return }

        // A wobbly divider, then a hand-drawn check mark in front of each finding.
        let divider = Sketch.line(
            from: CGPoint(x: frame.minX + 388, y: frame.minY + 16),
            to: CGPoint(x: frame.minX + 388, y: frame.maxY - 16),
            wobble: 3,
            seed: 303
        )
        context.stroke(divider, with: .color(Marker.green.opacity(0.5)), style: thin)

        for index in content.findings.indices {
            let center = CGPoint(x: frame.minX + 408, y: frame.minY + 30 + CGFloat(index) * 32)
            context.stroke(checkMark(at: center, seed: 310 + index * 2), with: .color(Marker.green), style: ink)
        }
    }

    private func checkMark(at center: CGPoint, seed: Int) -> Path {
        var path = Sketch.line(
            from: CGPoint(x: center.x - 8, y: center.y),
            to: CGPoint(x: center.x - 3, y: center.y + 7),
            wobble: 1,
            seed: seed
        )
        path.addPath(Sketch.line(
            from: CGPoint(x: center.x - 3, y: center.y + 7),
            to: CGPoint(x: center.x + 9, y: center.y - 9),
            wobble: 1.5,
            seed: seed + 1
        ))
        return path
    }
}
