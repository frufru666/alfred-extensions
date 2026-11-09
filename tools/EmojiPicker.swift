// Emoji Picker: native panel (PickerPanel.swift) over the bundled emoji catalogue.
//   emoji-picker panel "<initial query>"   show the picker; prints Alfred JSON {arg, mode: paste|copy}
//   emoji-picker search "<query>"          JSON list of matches in ranking order (used by tools/check.py)
//   emoji-picker record "<emoji>"          count a use (also done by the panel)
import AppKit
import Foundation

struct Emoji: Codable {
    let id: String
    let emoji: String
    let name: String
    let shortcode: String
    let keywords: String
    let category: String
}
struct Usage: Codable { var count: Int; var last: Double }

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let args = Array(CommandLine.arguments.dropFirst())
let historyURL = dataDir.appendingPathComponent("usage.json")

func loadUsage() -> [String: Usage] {
    (try? Data(contentsOf: historyURL)).flatMap { try? JSONDecoder().decode([String: Usage].self, from: $0) } ?? [:]
}

func record(_ value: String, in entries: [Emoji]) throws {
    guard entries.contains(where: { $0.emoji == value }) else { throw NSError(domain: "Invalid emoji", code: 1) }
    var usage = loadUsage()
    usage[value] = Usage(count: (usage[value]?.count ?? 0) + 1, last: Date().timeIntervalSince1970)
    ensureDir(dataDir)
    try JSONEncoder().encode(usage).write(to: historyURL, options: .atomic)
}

/// Matches every word against name, shortcode, keywords and category; most used first, then catalogue order.
func ranked(_ entries: [Emoji], usage: [String: Usage], query: String) -> [Emoji] {
    let words = query.lowercased().replacingOccurrences(of: "_", with: " ").replacingOccurrences(of: ":", with: "")
        .split(whereSeparator: { $0.isWhitespace }).map(String.init)
    return entries.enumerated().filter { _, e in
        words.allSatisfy { (e.name + " " + e.shortcode + " " + e.keywords + " " + e.category + " " + e.emoji).lowercased().contains($0) }
    }.sorted { a, b in
        let ua = usage[a.element.emoji], ub = usage[b.element.emoji]
        if (ua?.count ?? 0) != (ub?.count ?? 0) { return (ua?.count ?? 0) > (ub?.count ?? 0) }
        if (ua?.last ?? 0) != (ub?.last ?? 0) { return (ua?.last ?? 0) > (ub?.last ?? 0) }
        return a.offset < b.offset
    }.map(\.element)
}

func run() throws {
    let entries = try JSONDecoder().decode([Emoji].self, from: Data(contentsOf: root.appendingPathComponent("emoji.json")))
    switch args.first ?? "panel" {
    case "record":
        guard args.count > 1 else { throw NSError(domain: "Missing emoji", code: 1) }
        try record(args[1], in: entries)
        print(args[1], terminator: "")

    case "search":
        let usage = loadUsage()
        let list = ranked(entries, usage: usage, query: args.count > 1 ? args[1] : "").map {
            ["id": $0.id, "emoji": $0.emoji, "name": $0.name, "frequent": usage[$0.emoji] != nil ? "1" : "0"]
        }
        FileHandle.standardOutput.write(try JSONSerialization.data(withJSONObject: list))

    default: // panel
        let usage = loadUsage()
        let o = PickerOptions()
        o.columns = 10
        o.visibleRows = 5
        o.placeholder = "Search emoji"
        o.initialQuery = args.count > 1 ? args[1] : ""
        o.hint = "↩ paste · ⌘↩ copy · esc close"
        let frequent = Set(ranked(entries, usage: usage, query: "").filter { usage[$0.emoji] != nil }.prefix(16).map(\.id))
        o.search = { query, done in
            done(ranked(entries, usage: usage, query: query).map { e in
                PickerTile(id: e.id, title: e.name, subtitle: "\(e.shortcode) · \(frequent.contains(e.id) ? "Frequently used" : e.category)",
                           glyph: e.emoji, payload: e.emoji)
            }, nil)
        }
        runPicker(o) { result in
            guard let r = result else { exit(0) }
            try? record(r.tile.payload, in: entries)
            alfredOutput(arg: r.tile.payload, mode: r.action == .copy ? "copy" : "paste")
            exit(0)
        }
    }
}

do { try run() } catch {
    fputs("Emoji Picker: \(error)\n", stderr)
    exit(1)
}
