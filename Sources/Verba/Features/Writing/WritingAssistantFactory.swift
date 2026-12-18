@MainActor
enum WritingAssistantFactory {

    static func make() -> WritingAssistant {
        if #available(macOS 26.0, *) {
            #if canImport(FoundationModels)
                return FoundationModelsWritingAssistant()
            #else
                return UnavailableWritingAssistant()
            #endif
        }
        return UnavailableWritingAssistant()
    }
}
