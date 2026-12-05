import Foundation

// ponytail: unofficial API with pinned client versions. If YouTube starts
// refusing them, bump the versions to what music.youtube.com currently sends.

/// YouTube Music's catalog, through the endpoints its own web and Android apps
/// call. No key or sign-in; the song's title and artist are sent to YouTube.
enum YouTubeMusic {
    struct Song {
        let videoId: String
        let cover: URL
    }

    struct Lyrics {
        let synced: [(time: Double, text: String)]
        let plain: String
    }

    private struct Client {
        let context: [String: Any]
        let agent: String?
    }

    private static let web = Client(
        context: ["client": ["clientName": "WEB_REMIX", "clientVersion": "1.20241127.01.00"]], agent: nil
    )
    // The web client has lyrics only as plain text; the Android one has them timed.
    private static let android = Client(
        context: ["client": ["clientName": "ANDROID_MUSIC", "clientVersion": "7.27.52", "androidSdkVersion": 34]],
        agent: "com.google.android.apps.youtube.music/7.27.52 (Linux; U; Android 14) gzip"
    )
    private static let songsOnly = "EgWKAQIIAWoKEAkQBRAKEAMQBA=="
    private static let coverSize = "w1200-h1200-l90-rj"

    // Only the fields read below, so a reply is kilobytes instead of megabytes.
    private static let searchFields = "contents.tabbedSearchResultsRenderer.tabs.tabRenderer.content.sectionListRenderer"
        + ".contents.musicShelfRenderer.contents.musicResponsiveListItemRenderer(flexColumns,thumbnail,playlistItemData)"
    private static let nextFields = "contents.singleColumnMusicWatchNextResultsRenderer.tabbedRenderer"
        + ".watchNextTabbedResultsRenderer.tabs.tabRenderer.endpoint.browseEndpoint.browseId"

    @MainActor private static var songs: [String: Task<Song?, Never>] = [:]

    /// The catalog song with this title by this artist, and its cover at 1200 px.
    /// Asked once per song: the cover and the lyrics both want it.
    @MainActor
    static func song(title: String, artist: String, duration: TimeInterval) async -> Song? {
        let key = "\(title)|\(artist)"
        if let task = songs[key] { return await task.value }
        // ponytail: emptied wholesale at 64 songs; an LRU if going back to older songs matters.
        if songs.count >= 64 { songs.removeAll() }
        let task = Task { await search(title: title, artist: artist, duration: duration) }
        songs[key] = task
        return await task.value
    }

    private static func search(title: String, artist: String, duration: TimeInterval) async -> Song? {
        guard let reply = await call(
            "search", ["query": "\(title) \(artist)", "params": songsOnly], client: web, fields: searchFields
        ) else { return nil }
        var best: (song: Song, distance: Double)?
        for item in values(of: "musicResponsiveListItemRenderer", in: reply) {
            guard let item = item as? [String: Any],
                  let videoId = (item["playlistItemData"] as? [String: Any])?["videoId"] as? String,
                  let thumb = values(of: "url", in: item["thumbnail"] as Any).compactMap({ $0 as? String }).last,
                  let base = thumb.split(separator: "=").first,
                  let cover = URL(string: "\(base)=\(coverSize)")
            else { continue }
            let columns = (item["flexColumns"] as? [Any] ?? []).map { texts(in: $0) }
            guard columns.count >= 2, matches(columns[0], title) else { continue }
            // "Artist • Album • 3:22"
            let details = columns[1].components(separatedBy: " • ")
            let credited = details.first ?? ""
            guard leadArtist(credited) == leadArtist(artist) else { continue }
            // The same song is often listed as single, album track and remix; the length tells the cut.
            let distance = details.last.flatMap(seconds).map { abs($0 - duration) } ?? .infinity
            if best.map({ distance < $0.distance }) ?? true { best = (Song(videoId: videoId, cover: cover), distance) }
            if duration <= 0 || distance <= 2 { break }
        }
        return best?.song
    }

    private static func seconds(_ clock: String) -> Double? {
        let parts = clock.split(separator: ":").compactMap { Double($0) }
        guard (2 ... 3).contains(parts.count), parts.count == clock.split(separator: ":").count else { return nil }
        return parts.reduce(0) { $0 * 60 + $1 }
    }

    static func lyrics(videoId: String) async -> Lyrics? {
        guard let next = await call("next", ["videoId": videoId], client: web, fields: nextFields),
              let browseId = values(of: "browseId", in: next).compactMap({ $0 as? String }).first(where: { $0.hasPrefix("MPLY") }),
              let page = await call("browse", ["browseId": browseId], client: android, fields: "contents")
        else { return nil }

        let synced: [(time: Double, text: String)] = values(of: "timedLyricsData", in: page)
            .compactMap { $0 as? [[String: Any]] }.first?
            .compactMap { line in
                guard let text = (line["lyricLine"] as? String)?.trimmingCharacters(in: .whitespaces),
                      !text.isEmpty, text != "♪",
                      let start = ((line["cueRange"] as? [String: Any])?["startTimeMilliseconds"] as? String).flatMap(Double.init)
                else { return nil }
                return (start / 1000, text)
            } ?? []
        let plain = values(of: "musicDescriptionShelfRenderer", in: page).first.map { texts(in: ($0 as? [String: Any])?["description"] as Any) } ?? ""
        let lyrics = Lyrics(synced: synced, plain: plain.isEmpty ? synced.map(\.text).joined(separator: "\n") : plain)
        return lyrics.plain.isEmpty ? nil : lyrics
    }

    private static func call(_ endpoint: String, _ body: [String: Any], client: Client, fields: String) async -> Any? {
        guard let url = URL(string: "https://music.youtube.com/youtubei/v1/\(endpoint)?prettyPrint=false") else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(fields, forHTTPHeaderField: "X-Goog-FieldMask")
        if let agent = client.agent { request.setValue(agent, forHTTPHeaderField: "User-Agent") }
        request.httpBody = try? JSONSerialization.data(withJSONObject: body.merging(["context": client.context]) { $1 })
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200
        else { return nil }
        return try? JSONSerialization.jsonObject(with: data)
    }

    /// Every value under `key`, at any depth; arrays keep their order. The
    /// replies nest the same renderers at depths that shift between app versions.
    private static func values(of key: String, in node: Any) -> [Any] {
        if let dict = node as? [String: Any] {
            if let hit = dict[key] { return [hit] }
            return dict.values.flatMap { values(of: key, in: $0) }
        }
        if let list = node as? [Any] { return list.flatMap { values(of: key, in: $0) } }
        return []
    }

    /// A renderer's visible text, joined from its runs.
    private static func texts(in node: Any) -> String {
        values(of: "runs", in: node).compactMap { $0 as? [[String: Any]] }.first?
            .compactMap { $0["text"] as? String }.joined() ?? ""
    }

    private static func fold(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).trimmingCharacters(in: .whitespaces)
    }

    private static func matches(_ a: String, _ b: String) -> Bool { fold(a) == fold(b) }
    private static let artistSeparator = #/(?i)\s*(,|&|\+|\band\b|\bx\b|\bfeat\.?|\bft\.?)\s*/#

    /// The first name credited. Players and the catalog join a list of
    /// artists differently, "A, B and C" against "A, B & C", but agree on who leads.
    static func leadArtist(_ credit: String) -> String {
        fold(credit.split(separator: artistSeparator, maxSplits: 1).first.map(String.init) ?? credit)
    }
}
