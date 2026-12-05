import Foundation

/// Finds a song's lyrics. LRCLIB and YouTube Music are asked at once; the
/// timed set that fits this recording wins, so a miss on one costs no extra wait.
enum LyricsSearch {
    struct Found {
        var synced: [(time: Double, text: String)] = []
        var plain = ""
    }

    /// LRCLIB's own exact lookup allows this much, and a cut further off drifts audibly.
    private static let durationTolerance = 2.0

    @MainActor private static var cache: [String: Task<Found, Never>] = [:]

    /// One search per song: a replay or a second caller gets the first answer.
    @MainActor
    static func lyrics(title: String, artist: String, duration: TimeInterval) async -> Found {
        let query = clean(title: title, artist: artist)
        let key = "\(query.title)|\(query.artist)"
        if let task = cache[key] { return await task.value }
        // ponytail: emptied wholesale at 64 songs; an LRU if going back to older songs matters.
        if cache.count >= 64 { cache.removeAll() }
        let task = Task { await search(title: query.title, artist: query.artist, duration: duration) }
        cache[key] = task
        let found = await task.value
        // A miss may be a dropped connection, so it is asked again next time.
        if found.synced.isEmpty && found.plain.isEmpty { cache[key] = nil }
        return found
    }

    private static func search(title: String, artist: String, duration: TimeInterval) async -> Found {
        // Not `async let`: leaving scope would wait for it even when LRCLIB already fits.
        let catalog = Task { await YouTubeMusic.song(title: title, artist: artist, duration: duration) }
        let entries = await lrclib(title: title, artist: artist)

        let timed = entries.filter { $0.syncedLyrics?.isEmpty == false }
        let nearest = duration > 0 ? timed.min { $0.distance(to: duration) < $1.distance(to: duration) } : timed.first
        let plain = entries.lazy.compactMap { $0.plainLyrics?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty } ?? ""

        if let nearest, duration <= 0 || nearest.distance(to: duration) <= durationTolerance {
            return Found(synced: parseLRC(nearest.syncedLyrics ?? ""), plain: plain)
        }
        if let song = await catalog.value, let catalogLyrics = await YouTubeMusic.lyrics(videoId: song.videoId) {
            if !catalogLyrics.synced.isEmpty || nearest == nil {
                return Found(synced: catalogLyrics.synced, plain: plain.isEmpty ? catalogLyrics.plain : plain)
            }
        }
        // Another cut's timing still has the right words in the right order.
        return Found(synced: parseLRC(nearest?.syncedLyrics ?? ""), plain: plain)
    }

    // MARK: - LRCLIB

    private struct LRCLibEntry: Decodable {
        let plainLyrics: String?
        let syncedLyrics: String?
        let duration: Double?

        func distance(to seconds: Double) -> Double { abs((duration ?? 0) - seconds) }
    }

    private static func lrclib(title: String, artist: String) async -> [LRCLibEntry] {
        var components = URLComponents(string: "https://lrclib.net/api/search")
        components?.queryItems = [
            URLQueryItem(name: "track_name", value: title),
            URLQueryItem(name: "artist_name", value: artist),
        ]
        guard let url = components?.url,
              let (data, response) = try? await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 8)),
              (response as? HTTPURLResponse)?.statusCode == 200
        else { return [] }
        return (try? JSONDecoder().decode([LRCLibEntry].self, from: data)) ?? []
    }

    // [mm:ss], [mm:ss.xx] or [mm:ss.xxx]
    private static let lrcTimestamp = #/\[(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\]/#

    static func parseLRC(_ lrc: String) -> [(time: Double, text: String)] {
        lrc.split(separator: "\n").compactMap { line -> (time: Double, text: String)? in
            guard let match = line.firstMatch(of: lrcTimestamp) else { return nil }
            let (_, minutes, seconds, fraction) = match.output
            let part = fraction.map { (Double($0) ?? 0) / pow(10, Double($0.count)) } ?? 0
            let time = (Double(minutes) ?? 0) * 60 + (Double(seconds) ?? 0) + part
            let text = line[match.range.upperBound...].trimmingCharacters(in: .whitespaces)
            return text.isEmpty ? nil : (time, text)
        }
        .sorted { $0.time < $1.time }
    }

    // MARK: - Query

    private static let separator = #/\s+\|\s*.*$/#
    private static let noiseInBrackets =
        #/(?i)\s*[(\[][^)\]]*\b(official|video|audio|lyrics?|lyrical|visuali[sz]er|remaster(ed)?|hd|hq|4k|m/?v|explicit|full song|feat|ft|with)\b[^)\]]*[)\]]/#
    private static let reissueSuffix = #/(?i)\s+-\s+[^-]*remaster[^-]*$/#
    private static let featuring = #/(?i)\s+(feat|ft)\.?\s.*$/#
    private static let channelSuffix = #/(?i)(\s*-\s*topic|vevo|\s+official)$/#
    private static let and = #/(?i)\s+and\s+/#

    /// The title and artist a lyrics site files the song under. A video's
    /// title carries its uploader's decoration: "Artist - Song (Official
    /// Video) | Credits", and its artist is the channel, "ArtistVEVO".
    static func clean(title: String, artist: String) -> (title: String, artist: String) {
        var title = tidy(title.replacing(separator, with: "")
            .replacing(noiseInBrackets, with: "")
            .replacing(reissueSuffix, with: "")
            .replacing(featuring, with: ""))
        // YouTube Music credits "A, B and C"; LRCLIB finds nothing for the
        // word "and" but matches "A, B & C", and "Simon & Garfunkel" alike.
        var artist = tidy(artist.replacing(channelSuffix, with: "").replacing(and, with: " & "))

        let parts = title.components(separatedBy: " - ")
        if parts.count == 2 {
            let (left, right) = (tidy(parts[0]), tidy(parts[1]))
            // The title's spelling of the artist, "The Weeknd" over the channel's "TheWeeknd".
            if artist.isEmpty || squashed(left) == squashed(artist) {
                (title, artist) = (right, left)
            } else if squashed(right) == squashed(artist) {
                title = left
            }
        }
        return (title, artist)
    }

    /// Accents folded for Latin script only: in Devanagari or Arabic the
    /// "diacritics" are vowels, and folding them spells another word.
    private static func tidy(_ s: String) -> String {
        let latin = s.unicodeScalars.allSatisfy { $0.value < 0x0250 || $0 == "\u{FFFD}" }
        let folded = latin ? s.folding(options: .diacriticInsensitive, locale: nil) : s
        return folded.replacingOccurrences(of: "\u{FFFD}", with: "")
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private static func squashed(_ s: String) -> String {
        s.lowercased().filter { !$0.isWhitespace }
    }
}
