// Run from the repo root:
//   swiftc -parse-as-library Visor/managers/LyricsSearch.swift Visor/managers/YouTubeMusic.swift \
//     scripts/check-lyrics-search.swift -o /tmp/check-lyrics-search && /tmp/check-lyrics-search

@main
enum CheckLyricsSearch {
    static func main() {
        func expect(_ title: String, _ artist: String, _ want: (String, String)) {
            let got = LyricsSearch.clean(title: title, artist: artist)
            precondition(got == want, "\(title) / \(artist) -> \(got), want \(want)")
        }

        // What a music app sends is left alone.
        expect("Only Mine", "Darshan Raval", ("Only Mine", "Darshan Raval"))
        expect("Shehzaadi", "SINASH & Phenom", ("Shehzaadi", "SINASH & Phenom"))
        expect("Don't Stop Me Now", "Queen", ("Don't Stop Me Now", "Queen"))
        // A video upload's decoration comes off.
        expect("The Weeknd - Blinding Lights (Official Video)", "TheWeekndVEVO", ("Blinding Lights", "The Weeknd"))
        expect(
            "Only Mine - Darshan Raval | Siddharth B.| Youngveer | Official Lyrical Video", "Darshan Raval",
            ("Only Mine", "Darshan Raval")
        )
        expect("Tum Hi Ho [Full Song] Aashiqui 2", "T-Series", ("Tum Hi Ho Aashiqui 2", "T-Series"))
        expect("Shape of You (feat. Someone) [4K]", "Ed Sheeran - Topic", ("Shape of You", "Ed Sheeran"))
        expect("Here Comes the Sun - Remastered 2009", "The Beatles", ("Here Comes the Sun", "The Beatles"))
        expect("Song ft. Guest", "Artist", ("Song", "Artist"))
        // Latin accents fold; Devanagari vowel signs are letters and stay.
        expect("Beyoncé", "Halo", ("Beyonce", "Halo"))
        expect("तुम ही हो", "अरिजीत सिंह", ("तुम ही हो", "अरिजीत सिंह"))
        // LRCLIB finds nothing for a credit joined with "and".
        expect(
            "Only Mine", "Darshan Raval, Siddharth Amit Bhavsar and Youngveer",
            ("Only Mine", "Darshan Raval, Siddharth Amit Bhavsar & Youngveer")
        )
        expect("Brandy", "Andy and Sandra", ("Brandy", "Andy & Sandra"))
        precondition(YouTubeMusic.leadArtist("Darshan Raval, Siddharth Amit Bhavsar & Youngveer") == "darshan raval")
        precondition(YouTubeMusic.leadArtist("Simon and Garfunkel") == YouTubeMusic.leadArtist("Simon & Garfunkel"))
        precondition(YouTubeMusic.leadArtist("Alexandra Stan") == "alexandra stan")
        precondition(YouTubeMusic.leadArtist("SINASH x Phenom") == "sinash")
        // A title that only looks like "Artist - Song" keeps both halves.
        expect("Love - Live", "Someone", ("Love - Live", "Someone"))

        let lines = LyricsSearch.parseLRC("[00:01.50] one\n[00:00.25]zero\n[01:02.345] three\n[00:03.00]\n[00:04] four")
        precondition(lines.map(\.text) == ["zero", "one", "four", "three"])
        precondition(lines.map(\.time) == [0.25, 1.5, 4, 62.345])
        print("lyrics search: ok")
    }
}
