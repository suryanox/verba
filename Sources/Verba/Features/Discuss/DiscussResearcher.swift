import Foundation

struct ResearchSnippet: Equatable, Sendable {
    let title: String
    let url: URL
    let summary: String
}

struct ResearchBrief: Equatable, Sendable {
    let query: String?
    let snippets: [ResearchSnippet]

    var sources: [ResearchSource] {
        snippets.map { ResearchSource(title: $0.title, url: $0.url) }
    }

    var isEmpty: Bool {
        snippets.isEmpty
    }
}

protocol ResearchFetching: Sendable {
    func search(query: String) async throws -> [ResearchSnippet]
}

/// Searches Wikipedia and DuckDuckGo Instant Answer over HTTPS without requiring API keys.
struct WebResearchFetcher: ResearchFetching {
    private static let timeout: TimeInterval = 7
    private static let userAgent = "Verba/1.0 (macOS Discuss Assistant)"

    func search(query: String) async throws -> [ResearchSnippet] {
        let cleaned = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return [] }

        async let wiki = fetchWikipedia(query: cleaned)
        async let ddg = fetchDuckDuckGo(query: cleaned)

        let combined = (await wiki) + (await ddg)
        return deduplicated(combined)
    }

    private func fetchWikipedia(query: String) async -> [ResearchSnippet] {
        guard let searchURL = wikipediaSearchURL(for: query),
              let searchData = try? await get(searchURL),
              let searchResponse = try? JSONDecoder().decode(WikiSearchResponse.self, from: searchData) else {
            return []
        }

        let pageIDs = searchResponse.query.search.prefix(2).map(\.pageid)
        guard !pageIDs.isEmpty,
              let detailsURL = wikipediaExtractsURL(pageIDs: pageIDs),
              let detailsData = try? await get(detailsURL),
              let details = try? JSONDecoder().decode(WikiPagesResponse.self, from: detailsData) else {
            return []
        }

        return pageIDs.compactMap { id in
            guard let page = details.query.pages[String(id)],
                  let urlString = page.fullurl,
                  let url = URL(string: urlString),
                  let extract = page.extract?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !extract.isEmpty else {
                return nil
            }
            return ResearchSnippet(title: page.title, url: url, summary: String(extract.prefix(900)))
        }
    }

    private func fetchDuckDuckGo(query: String) async -> [ResearchSnippet] {
        guard let url = duckDuckGoURL(for: query),
              let data = try? await get(url),
              let response = try? JSONDecoder().decode(DDGResponse.self, from: data) else {
            return []
        }

        var snippets: [ResearchSnippet] = []
        let abstract = response.abstractText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !abstract.isEmpty, let abstractURL = URL(string: response.abstractURL) {
            let sourceName = response.abstractSource.isEmpty ? "Summary" : response.abstractSource
            let title = response.heading.isEmpty ? sourceName : response.heading
            snippets.append(ResearchSnippet(title: title, url: abstractURL, summary: String(abstract.prefix(700))))
        }

        let answer = response.answer.trimmingCharacters(in: .whitespacesAndNewlines)
        if !answer.isEmpty, let fallbackURL = URL(string: "https://duckduckgo.com") {
            snippets.append(ResearchSnippet(title: "Direct Answer", url: fallbackURL, summary: answer))
        }

        if snippets.isEmpty {
            for topic in response.relatedTopics.prefix(2) {
                guard let text = topic.text?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !text.isEmpty,
                      let urlString = topic.firstURL,
                      let topicURL = URL(string: urlString) else { continue }
                let label = text.components(separatedBy: " - ").first ?? "Related"
                snippets.append(
                    ResearchSnippet(title: String(label.prefix(60)), url: topicURL, summary: String(text.prefix(400)))
                )
            }
        }
        return snippets
    }

    private func get(_ url: URL) async throws -> Data {
        var request = URLRequest(url: url, timeoutInterval: Self.timeout)
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200 ..< 300).contains(http.statusCode) {
            throw ArticleError.badStatus(http.statusCode)
        }
        return data
    }

    private func wikipediaSearchURL(for query: String) -> URL? {
        var components = URLComponents(string: "https://en.wikipedia.org/w/api.php")
        components?.queryItems = [
            URLQueryItem(name: "action", value: "query"),
            URLQueryItem(name: "list", value: "search"),
            URLQueryItem(name: "srsearch", value: query),
            URLQueryItem(name: "srlimit", value: "3"),
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "utf8", value: "1"),
        ]
        return components?.url
    }

    private func wikipediaExtractsURL(pageIDs: [Int]) -> URL? {
        var components = URLComponents(string: "https://en.wikipedia.org/w/api.php")
        components?.queryItems = [
            URLQueryItem(name: "action", value: "query"),
            URLQueryItem(name: "prop", value: "extracts|info"),
            URLQueryItem(name: "exintro", value: "1"),
            URLQueryItem(name: "explaintext", value: "1"),
            URLQueryItem(name: "exchars", value: "900"),
            URLQueryItem(name: "inprop", value: "url"),
            URLQueryItem(name: "pageids", value: pageIDs.map(String.init).joined(separator: "|")),
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "utf8", value: "1"),
        ]
        return components?.url
    }

    private func duckDuckGoURL(for query: String) -> URL? {
        var components = URLComponents(string: "https://api.duckduckgo.com/")
        components?.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "no_html", value: "1"),
            URLQueryItem(name: "skip_disambig", value: "1"),
        ]
        return components?.url
    }

    private func deduplicated(_ snippets: [ResearchSnippet]) -> [ResearchSnippet] {
        var seen = Set<String>()
        return snippets.filter { seen.insert($0.url.absoluteString).inserted }
    }
}

private struct WikiSearchHit: Decodable {
    let pageid: Int
}

private struct WikiSearchQuery: Decodable {
    let search: [WikiSearchHit]
}

private struct WikiSearchResponse: Decodable {
    let query: WikiSearchQuery
}

private struct WikiPage: Decodable {
    let title: String
    let extract: String?
    let fullurl: String?
}

private struct WikiPagesQuery: Decodable {
    let pages: [String: WikiPage]
}

private struct WikiPagesResponse: Decodable {
    let query: WikiPagesQuery
}

private struct DDGTopic: Decodable {
    let text: String?
    let firstURL: String?

    enum CodingKeys: String, CodingKey {
        case text = "Text"
        case firstURL = "FirstURL"
    }
}

private struct DDGResponse: Decodable {
    let heading: String
    let abstractText: String
    let abstractSource: String
    let abstractURL: String
    let answer: String
    let relatedTopics: [DDGTopic]

    enum CodingKeys: String, CodingKey {
        case heading = "Heading"
        case abstractText = "AbstractText"
        case abstractSource = "AbstractSource"
        case abstractURL = "AbstractURL"
        case answer = "Answer"
        case relatedTopics = "RelatedTopics"
    }

    /// DuckDuckGo changes the type of some fields from query to query ("Answer" is sometimes an object),
    /// so each field falls back to empty instead of failing the whole response.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        heading = (try? container.decode(String.self, forKey: .heading)) ?? ""
        abstractText = (try? container.decode(String.self, forKey: .abstractText)) ?? ""
        abstractSource = (try? container.decode(String.self, forKey: .abstractSource)) ?? ""
        abstractURL = (try? container.decode(String.self, forKey: .abstractURL)) ?? ""
        answer = (try? container.decode(String.self, forKey: .answer)) ?? ""
        relatedTopics = (try? container.decode([DDGTopic].self, forKey: .relatedTopics)) ?? []
    }
}

/// Plans what to look up from the conversation context and gathers concise research before answering.
@MainActor
struct DiscussResearcher {
    let assistant: any WritingAssistant
    let articleFetcher: any ArticleFetching
    let researchFetcher: any ResearchFetching

    /// A lookup that takes longer than this is abandoned, so a slow connection never leaves "Researching…" hanging.
    nonisolated private static let searchTimeout: Double = 8

    func research(
        for message: String,
        history: [DiscussionTurn],
        progress: (String) -> Void
    ) async throws -> ResearchBrief {
        var snippets = await fetchMentionedURLs(in: message, progress: progress)

        let planInput = DiscussContextFormatter.planningInput(message: message, history: history)
        let rawPlan = try await assistant.transform(planInput, using: .planResearch)
        let query = Self.parseSearchQuery(from: rawPlan, fallbackMessage: message)

        if let query {
            progress("Researching “\(query)”…")
            snippets.append(contentsOf: await search(query))
        }

        let unique = deduplicated(snippets).prefix(3)
        return ResearchBrief(query: query, snippets: Array(unique))
    }

    /// Races the lookup against a timer. Failures and timeouts both come back as "nothing found".
    private func search(_ query: String) async -> [ResearchSnippet] {
        let fetcher = researchFetcher
        return await withTaskGroup(of: [ResearchSnippet]?.self) { group in
            group.addTask {
                try? await fetcher.search(query: query)
            }
            group.addTask {
                try? await Task.sleep(for: .seconds(Self.searchTimeout))
                return nil
            }
            let first = (await group.next()).flatMap { $0 }
            group.cancelAll()
            return first ?? []
        }
    }

    nonisolated static func parseSearchQuery(from planOutput: String, fallbackMessage: String) -> String? {
        let trimmed = planOutput.trimmingCharacters(in: .whitespacesAndNewlines)
        let firstLine = trimmed.components(separatedBy: .newlines).first?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let upper = firstLine.uppercased()

        if upper == "NONE" || upper.hasPrefix("NONE ") || upper.hasPrefix("NONE—") || upper.hasPrefix("NONE-") {
            return nil
        }
        if upper.hasPrefix("SEARCH:") {
            let query = String(firstLine.dropFirst("SEARCH:".count))
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
            return query.isEmpty ? nil : String(query.prefix(80))
        }
        // The planner didn't follow the format. Fall back to the topic words in what was said, never the whole
        // sentence, so as little of the conversation as possible is sent to a search engine.
        return keywords(from: fallbackMessage)
    }

    private nonisolated static let fillerWords: Set<String> = [
        "the", "and", "but", "for", "you", "your", "are", "was", "were", "can", "could", "would", "should",
        "will", "does", "did", "what", "when", "where", "who", "why", "how", "which", "tell", "about", "please",
        "explain", "give", "show", "this", "that", "these", "those", "with", "from", "then", "than", "there",
        "here", "some", "any", "more", "also", "just", "like", "know", "want", "need", "let", "lets", "talk",
        "say", "said", "have", "has", "had", "been", "being", "its", "into", "over", "really", "actually"
    ]

    /// Up to six distinct topic words from a spoken message, in order, or nil when nothing useful is left.
    nonisolated static func keywords(from message: String) -> String? {
        var seen = Set<String>()
        let words = message.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { $0.count > 2 && !fillerWords.contains($0) && seen.insert($0).inserted }
        guard !words.isEmpty else { return nil }
        return words.prefix(6).joined(separator: " ")
    }

    private func fetchMentionedURLs(in text: String, progress: (String) -> Void) async -> [ResearchSnippet] {
        let urls = Self.extractURLs(from: text).prefix(2)
        guard !urls.isEmpty else { return [] }
        progress("Reading linked page…")

        var results: [ResearchSnippet] = []
        for url in urls {
            guard let html = try? await articleFetcher.html(from: url) else { continue }
            let article = ArticleExtractor().extract(from: html)
            let body = article.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !body.isEmpty else { continue }
            let title = article.title.isEmpty ? (url.host ?? url.absoluteString) : article.title
            results.append(ResearchSnippet(title: title, url: url, summary: String(body.prefix(1_000))))
        }
        return results
    }

    nonisolated static func extractURLs(from text: String) -> [URL] {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else {
            return []
        }
        let range = NSRange(location: 0, length: (text as NSString).length)
        return detector.matches(in: text, range: range).compactMap { match in
            guard let url = match.url,
                  let scheme = url.scheme?.lowercased(),
                  scheme == "http" || scheme == "https" else {
                return nil
            }
            return url
        }
    }

    private func deduplicated(_ snippets: [ResearchSnippet]) -> [ResearchSnippet] {
        var seen = Set<String>()
        return snippets.filter { seen.insert($0.url.absoluteString).inserted }
    }
}
