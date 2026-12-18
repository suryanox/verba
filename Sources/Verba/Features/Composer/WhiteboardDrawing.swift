import SwiftUI

/// Crisp vector connectors drawn on the plain whiteboard. Cards, labels, and icons are drawn in WhiteboardView.
extension WhiteboardView {
    func connectors(_ size: CGSize) -> some View {
        Canvas { context, _ in
            drawArrows(&context)
        }
        .frame(width: size.width, height: size.height)
    }

    private func drawArrows(_ context: inout GraphicsContext) {
        let arrowColor = Color(red: 0.45, green: 0.49, blue: 0.56)
        let stroke = StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round)

        for index in 0 ..< max(content.steps.count - 1, 0) {
            let from = layout.cardFrame(index)
            let target = layout.cardFrame(index + 1)
            let path: Path
            if layout.row(of: index) == layout.row(of: index + 1) {
                let start = CGPoint(x: from.maxX + 4, y: from.minY + 52)
                let end = CGPoint(x: target.minX - 6, y: target.minY + 52)
                path = straightArrow(from: start, to: end)
            } else {
                let start = CGPoint(x: from.midX, y: from.maxY + 4)
                let end = CGPoint(x: target.midX, y: target.minY - 6)
                path = curvedArrow(from: start, to: end)
            }
            context.stroke(path, with: .color(arrowColor), style: stroke)
        }

        if content.hasResult, let last = content.steps.indices.last {
            let from = layout.cardFrame(last)
            let start = CGPoint(x: from.midX, y: from.maxY + 4)
            let end = CGPoint(x: from.midX, y: layout.resultFrame.minY - 6)
            context.stroke(straightArrow(from: start, to: end), with: .color(arrowColor), style: stroke)
        }
    }

    private func straightArrow(from start: CGPoint, to end: CGPoint) -> Path {
        var path = Path()
        path.move(to: start)
        path.addLine(to: end)
        let angle = atan2(end.y - start.y, end.x - start.x)
        path.addPath(arrowHead(at: end, angle: angle))
        return path
    }

    private func curvedArrow(from start: CGPoint, to end: CGPoint) -> Path {
        let midY = (start.y + end.y) / 2
        var path = Path()
        path.move(to: start)
        path.addCurve(
            to: end,
            control1: CGPoint(x: start.x, y: midY),
            control2: CGPoint(x: end.x, y: midY)
        )
        path.addPath(arrowHead(at: end, angle: .pi / 2))
        return path
    }

    private func arrowHead(at tip: CGPoint, angle: CGFloat) -> Path {
        var path = Path()
        for side in [CGFloat(-1), CGFloat(1)] {
            let direction = angle + .pi + side * 0.48
            let wing = CGPoint(x: tip.x + cos(direction) * 8, y: tip.y + sin(direction) * 8)
            path.move(to: tip)
            path.addLine(to: wing)
        }
        return path
    }
}
