import SwiftUI

/// The marker colors used on the whiteboard.
enum Marker {
    static let blue = Color(red: 0.12, green: 0.38, blue: 0.80)
    static let red = Color(red: 0.84, green: 0.25, blue: 0.22)
    static let green = Color(red: 0.14, green: 0.60, blue: 0.36)
    static let purple = Color(red: 0.44, green: 0.28, blue: 0.78)
    static let amber = Color(red: 0.78, green: 0.44, blue: 0.08)
    static let teal = Color(red: 0.08, green: 0.54, blue: 0.58)
    static let ink = Color(red: 0.13, green: 0.15, blue: 0.18)

    static func color(for kind: DiagramStepKind) -> Color {
        switch kind {
        case .trigger, .network: teal
        case .process: blue
        case .decision: amber
        case .storage: purple
        case .output: green
        }
    }
}

/// Where everything sits on the board, in board points (before it is scaled to fit the window).
/// From top to bottom: title and summary, the steps (up to four per row), then the result.
struct WhiteboardLayout {
    static let width: CGFloat = 860
    static let margin: CGFloat = 32
    static let cardHeight: CGFloat = 152
    static let columnGap: CGFloat = 44
    static let rowGap: CGFloat = 48
    static let headerHeight: CGFloat = 116
    static let resultHeight: CGFloat = 116
    static let sectionGap: CGFloat = 36
    static let bottomPadding: CGFloat = 24
    static let trayHeight: CGFloat = 0

    let stepCount: Int
    let perRow: Int
    let cardWidth: CGFloat
    let hasResult: Bool
    let boardSize: CGSize

    init(stepCount: Int, hasResult: Bool) {
        self.stepCount = stepCount
        self.hasResult = hasResult

        let perRow = stepCount <= 4 ? max(stepCount, 1) : (stepCount + 1) / 2
        let columns = CGFloat(perRow)
        let rows = CGFloat((max(stepCount, 1) + perRow - 1) / perRow)
        let stepsBottom = Self.headerHeight + rows * Self.cardHeight + (rows - 1) * Self.rowGap

        self.perRow = perRow
        cardWidth = min(210, (Self.width - Self.margin * 2 - (columns - 1) * Self.columnGap) / columns)
        boardSize = CGSize(
            width: Self.width,
            height: stepsBottom + (hasResult ? Self.sectionGap + Self.resultHeight : 0) + Self.bottomPadding
        )
    }

    init(content: DiagramContent) {
        self.init(stepCount: content.steps.count, hasResult: content.hasResult)
    }

    /// The board plus the marker tray underneath it.
    var totalHeight: CGFloat {
        boardSize.height + Self.trayHeight
    }

    var rows: Int {
        (max(stepCount, 1) + perRow - 1) / perRow
    }

    var titleFrame: CGRect {
        CGRect(x: Self.margin, y: 20, width: Self.width - Self.margin * 2, height: 32)
    }

    var summaryFrame: CGRect {
        CGRect(x: Self.margin, y: 58, width: Self.width - Self.margin * 2, height: 40)
    }

    var resultFrame: CGRect {
        let stepsBottom = Self.headerHeight + CGFloat(rows) * Self.cardHeight + CGFloat(rows - 1) * Self.rowGap
        return CGRect(
            x: Self.margin,
            y: stepsBottom + Self.sectionGap,
            width: Self.width - Self.margin * 2,
            height: Self.resultHeight
        )
    }

    func row(of index: Int) -> Int {
        index / perRow
    }

    /// Each row is centered, so a short last row sits in the middle instead of hugging the left edge.
    func cardFrame(_ index: Int) -> CGRect {
        let rowIndex = row(of: index)
        let inRow = min(perRow, stepCount - rowIndex * perRow)
        let rowWidth = CGFloat(inRow) * cardWidth + CGFloat(inRow - 1) * Self.columnGap
        let startX = (Self.width - rowWidth) / 2

        return CGRect(
            x: startX + CGFloat(index % perRow) * (cardWidth + Self.columnGap),
            y: Self.headerHeight + CGFloat(rowIndex) * (Self.cardHeight + Self.rowGap),
            width: cardWidth,
            height: Self.cardHeight
        )
    }

    /// Center point along the connector from step `index` to `index + 1`, used for edge labels.
    func edgeMidpoint(from index: Int) -> CGPoint {
        let from = cardFrame(index)
        let target = cardFrame(index + 1)
        if row(of: index) == row(of: index + 1) {
            return CGPoint(x: (from.maxX + target.minX) / 2, y: from.minY + 32)
        }
        return CGPoint(x: (from.midX + target.midX) / 2, y: (from.maxY + target.minY) / 2)
    }
}
