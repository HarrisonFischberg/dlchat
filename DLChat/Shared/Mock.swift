import SwiftUI

/// Design-phase sample data. The words and "encryption" here are placeholders so the
/// three concepts show identical content; nothing is encrypted. Replaced by DLCore in T003.
enum Mock {
    static let sampleWords = [
        "river", "amber", "cedar", "delta", "ember", "falcon", "granite", "harbor",
        "island", "juniper", "kettle", "lantern", "meadow", "nickel", "orchard", "pepper",
        "quartz", "ridge", "summit", "timber", "umber", "valley", "willow", "yarrow",
        "anchor", "basin", "copper", "dune", "elm", "fjord", "glacier", "hollow",
        "iris", "jade", "knoll", "lumen", "maple", "north", "oak", "pine",
        "quill", "raven", "sable", "tulip", "upland", "vesper", "wren", "zinc",
        "alder", "birch", "coral", "drift", "flint", "grove", "heron", "ivory",
        "marsh", "otter", "plum", "reed", "slate", "thistle", "wheat", "yew",
    ]

    static let groupName = "Maple Street"
    static let phrase = Array(sampleWords.shuffledStable(seed: 7).prefix(15))
    static let safety = ["otter", "slate", "ember"]

    /// Blueprint estimate: about 8 words of fixed overhead plus 0.43 per character.
    static func wordCount(for text: String) -> Int {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? 0 : max(11, 8 + Int((Double(t.count) * 0.43).rounded()))
    }

    static func words(for text: String) -> [String] {
        var h: UInt64 = 1469598103934665603
        for b in text.utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        return (0..<wordCount(for: text)).map { i in
            h = (h ^ UInt64(i + 1)) &* 1099511628211
            return sampleWords[Int(h >> 33) % sampleWords.count]
        }
    }

    static let receivedPlain = "doctor needed at the smith house now bring bandages"
    static var receivedWords: [String] { words(for: receivedPlain) }
    static let missingIndex = 9

    struct Entry: Identifiable {
        let id = UUID()
        let who: String
        let text: String
        let when: String
        let mine: Bool
    }

    static let log: [Entry] = [
        Entry(who: "Dana", text: "road blocked at bridge use river trail", when: "9:41", mine: false),
        Entry(who: "You", text: "copy that heading to the church", when: "9:44", mine: true),
        Entry(who: "Luis", text: "generator is out of fuel can you spare five gallons", when: "10:02", mine: false),
    ]
}

extension Array {
    /// Deterministic shuffle so screenshots match across runs.
    func shuffledStable(seed: UInt64) -> [Element] {
        var s = seed &* 6364136223846793005 &+ 1442695040888963407
        var a = self
        for i in stride(from: a.count - 1, to: 0, by: -1) {
            s = s &* 6364136223846793005 &+ 1442695040888963407
            a.swapAt(i, Int(s >> 33) % (i + 1))
        }
        return a
    }
}

extension Array where Element == String {
    func chunked(_ n: Int) -> [[String]] {
        stride(from: 0, to: count, by: n).map { Array(self[$0..<Swift.min($0 + n, count)]) }
    }
}

enum Screen: String, Hashable, CaseIterable {
    case create, compose, readout, decode, qr, scan, tones, listen, practice, radio, notice, settings, groups, chat, safety, meshmap
}

/// Launch argument for repeatable screenshots: `-screen create|compose|readout|decode|qr|scan|tones|listen|practice|radio|notice|settings|groups|chat|safety|meshmap`.
/// `practice`, `radio` and `settings` open Settings with the drill or the rules on top; `notice` shows the first-use gate.
struct Launch {
    let screen: Screen?
    init(_ args: [String] = ProcessInfo.processInfo.arguments) {
        func value(_ k: String) -> String? { args.firstIndex(of: k).flatMap { args.indices.contains($0 + 1) ? args[$0 + 1] : nil } }
        screen = value("-screen").flatMap(Screen.init(rawValue:))
    }
}
