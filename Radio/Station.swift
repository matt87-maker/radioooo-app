import UIKit

struct Station: Identifiable, Equatable {
    let id: String
    let name: String
    let subtitle: String
    let shortLabel: String
    let color: UIColor
    /// Tried in order. If one fails, the player moves to the next one.
    let streamURLs: [URL]

    static let kissKiss = Station(
        id: "kisskiss",
        name: "Radio Kiss Kiss",
        subtitle: "Italia",
        shortLabel: "KK",
        color: UIColor(red: 0.89, green: 0.07, blue: 0.24, alpha: 1),
        streamURLs: [
            // 128 kbps MP3 first: crisper than the 64 kbps AAC stream.
            URL(string: "https://kk.fluidstream.eu/KissKiss.mp3")!,
            URL(string: "https://ice07.fluidstream.net/KissKiss.mp3")!,
            URL(string: "https://kk.fluidstream.eu/KissKiss.aac")!,
            URL(string: "https://ice07.fluidstream.net/KissKiss.aac")!,
        ]
    )

    static let rtl1025 = Station(
        id: "rtl1025",
        name: "RTL 102.5",
        subtitle: "Italia",
        shortLabel: "RTL",
        color: UIColor(red: 0.93, green: 0.45, blue: 0.0, alpha: 1),
        streamURLs: [
            // Official HLS stream: the format iOS handles best.
            URL(string: "https://dd782ed59e2a4e86aabf6fc508674b59.msvdn.net/live/S97044836/tbbP8T1ZRPBL/playlist_audio.m3u8")!,
            URL(string: "https://streamingv2.shoutcast.com/rtl-1025")!,
            URL(string: "https://streamingv2.shoutcast.com/rtl-1025_48.aac")!,
        ]
    )

    static let deejay = Station(
        id: "deejay",
        name: "Radio Deejay",
        subtitle: "Italia",
        shortLabel: "DJ",
        color: UIColor(red: 0.0, green: 0.58, blue: 0.55, alpha: 1),
        streamURLs: [
            // Official HLS (HE-AAC, 48 kHz stereo).
            URL(string: "https://4c4b867c89244861ac216426883d1ad0.msvdn.net/radiodeejay/radiodeejay/master_ma.m3u8")!,
            URL(string: "https://streamcdnm1-4c4b867c89244861ac216426883d1ad0.msvdn.net/radiodeejay/radiodeejay/play1.m3u8")!,
        ]
    )

    static let original = Station(
        id: "original944",
        name: "Original 94.4",
        subtitle: "Ελλάδα",
        shortLabel: "94.4",
        color: UIColor(red: 0.05, green: 0.36, blue: 0.85, alpha: 1),
        streamURLs: [
            URL(string: "https://eco.onestreaming.com/proxy/original944/stream")!,
        ]
    )

    static let all: [Station] = [.kissKiss, .rtl1025, .deejay, .original]
}
