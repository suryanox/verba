extension String {

    var wordCount: Int {
        split { $0.isWhitespace || $0.isNewline }.count
    }

    var readingMinutes: Int {
        max(1, Int((Double(wordCount) / 230).rounded(.up)))
    }
}
