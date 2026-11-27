import Foundation

/// Result of extracting HTTP/HTTPS URLs from shared extension items or text.
enum SharedURLExtractionResult: Equatable {
    case single(URL)
    case multiple([URL])
    case noneFound
}

/// Validates and extracts HTTP/HTTPS URLs from shared `URL` objects and plain text.
enum SharedURLExtractor {
    static func validatedHTTPURL(from rawString: String) -> URL? {
        let trimmed = rawString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let url = URL(string: trimmed),
              let validated = validatedHTTPURL(from: url) else {
            return nil
        }
        return validated
    }

    static func validatedHTTPURL(from url: URL) -> URL? {
        guard let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host,
              !host.isEmpty else {
            return nil
        }
        return url
    }

    static func extractFromText(_ text: String) -> [URL] {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else {
            return []
        }

        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        let matches = detector.matches(in: text, options: [], range: range)

        var results: [URL] = []
        var seen = Set<String>()

        for match in matches {
            guard let url = match.url,
                  let valid = validatedHTTPURL(from: url) else { continue }
            if seen.insert(valid.absoluteString).inserted {
                results.append(valid)
            }
        }
        return results
    }

    static func classify(urls: [URL]) -> SharedURLExtractionResult {
        var unique: [URL] = []
        var seen = Set<String>()

        for url in urls {
            guard let valid = validatedHTTPURL(from: url) else { continue }
            if seen.insert(valid.absoluteString).inserted {
                unique.append(valid)
            }
        }

        switch unique.count {
        case 0:
            return .noneFound
        case 1:
            return .single(unique[0])
        default:
            return .multiple(unique)
        }
    }
}
