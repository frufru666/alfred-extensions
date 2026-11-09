// Inline torrent search for Alfred via apibay (The Pirate Bay's JSON API).
//   torrents "<query>"
import Foundation

renderBundledIcons([
    ("icon.png", "arrow.down.circle", .systemGreen),
    ("video.png", "film", .systemGreen),
    ("audio.png", "music.note", .systemGreen),
    ("apps.png", "app.badge", .systemGreen),
    ("games.png", "gamecontroller", .systemGreen),
    ("other.png", "doc", .systemGreen),
    ("book.png", "book.closed", .systemGreen),
    ("hint.png", "lightbulb", .systemYellow),
    ("warning.png", "exclamationmark.triangle", .systemYellow),
])

let rawQuery = (CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "").trimmingCharacters(in: .whitespaces)

// Sort commands: "/seeds" (default), "/new", "/size", "/small", "/peers". Any prefix works ("/n").
enum Sort: String, CaseIterable {
    case seeds, new, size, small, peers
    var label: String {
        switch self {
        case .seeds: return "most seeders"
        case .new: return "newest"
        case .size: return "largest"
        case .small: return "smallest"
        case .peers: return "most peers (seeders + leechers)"
        }
    }
}
var sort = Sort.seeds
var sortToken: String?
var words: [String] = []
for w in rawQuery.split(separator: " ").map(String.init) {
    if w.hasPrefix("/") { sortToken = String(w.dropFirst()).lowercased() } else { words.append(w) }
}
let query = words.joined(separator: " ")
if let t = sortToken {
    let match = Sort.allCases.first { $0.rawValue.hasPrefix(t) && !t.isEmpty } ?? (["seeders", "seed", "s"].contains(t) ? .seeds : nil)
    if let m = match { sort = m } else {
        // Unknown or bare "/": list the sort commands, Tab completes one.
        let base = query.isEmpty ? "" : query + " "
        output(Sort.allCases.map { s in
            Item(title: "/\(s.rawValue)", subtitle: "Sort by \(s.label)", valid: false, icon: icon("hint.png"), autocomplete: base + "/" + s.rawValue + " ")
        })
        exit(0)
    }
}
let showAdult = config("show_adult") == "1"
let trackers = [
    "udp://tracker.opentrackr.org:1337/announce", "udp://open.stealth.si:80/announce", "udp://tracker.torrent.eu.org:451/announce",
    "udp://exodus.desync.com:6969/announce", "udp://tracker.openbittorrent.com:6969/announce", "udp://open.demonii.com:1337/announce",
]

if query.isEmpty {
    output([message("Search torrents", "Sorted by \(sort.label) · add /new, /size, /small or /peers to re-sort · ↩ open magnet · ⌘↩ copy · ⌥↩ page", icon: "hint.png")])
    exit(0)
}

func size(_ bytes: Double) -> String {
    ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
}
func age(_ ts: Double) -> String {
    let d = Date().timeIntervalSince1970 - ts
    switch d {
    case ..<86400: return "today"
    case ..<(86400 * 60): return "\(Int(d / 86400)) days ago"
    case ..<(86400 * 730): return "\(Int(d / (86400 * 30))) months ago"
    default: return "\(Int(d / (86400 * 365))) years ago"
    }
}
func categoryIcon(_ cat: Int) -> String {
    switch cat / 100 {
    case 1: return "audio.png"
    case 2: return "video.png"
    case 3: return "apps.png"
    case 4: return "games.png"
    case 6: return cat == 601 ? "book.png" : "other.png"
    default: return "other.png"
    }
}

do {
    let url = URL(string: "https://apibay.org/q.php?q=\(urlEncode(query))")!
    guard let results = try fetchJSON(url) as? [[String: Any]] else { throw HTTPError.decode }
    let rows = results.filter { ($0["id"] as? String) != "0" }
        .filter { showAdult || (Int($0["category"] as? String ?? "") ?? 0) / 100 != 5 }
        .sorted { a, b in
            func n(_ r: [String: Any], _ k: String) -> Double { Double(r[k] as? String ?? "") ?? 0 }
            switch sort {
            case .seeds: return n(a, "seeders") > n(b, "seeders")
            case .new: return n(a, "added") > n(b, "added")
            case .size: return n(a, "size") > n(b, "size")
            case .small: return n(a, "size") < n(b, "size")
            case .peers: return n(a, "seeders") + n(a, "leechers") > n(b, "seeders") + n(b, "leechers")
            }
        }
    if rows.isEmpty { output([message("No torrents for “\(query)”", "", icon: "hint.png")]); exit(0) }
    let items: [Item] = rows.prefix(25).map { r in
        let name = r["name"] as? String ?? "?"
        let hash = r["info_hash"] as? String ?? ""
        let seeders = Int(r["seeders"] as? String ?? "") ?? 0
        let leechers = Int(r["leechers"] as? String ?? "") ?? 0
        let bytes = Double(r["size"] as? String ?? "") ?? 0
        let added = Double(r["added"] as? String ?? "") ?? 0
        let status = r["status"] as? String ?? ""
        let badge = status == "vip" ? " · VIP" : status == "trusted" ? " · trusted" : ""
        let magnet = "magnet:?xt=urn:btih:\(hash)&dn=\(urlEncode(name))" + trackers.map { "&tr=" + urlEncode($0) }.joined()
        let page = "https://thepiratebay.org/description.php?id=\(r["id"] as? String ?? "")"
        return Item(uid: hash, title: name, subtitle: "▲ \(seeders)  ▼ \(leechers) · \(size(bytes)) · \(age(added))\(badge) · sorted by \(sort.label)",
                    arg: magnet, icon: icon(categoryIcon(Int(r["category"] as? String ?? "") ?? 0)), quicklookurl: page,
                    text: ItemText(copy: magnet, largetype: name),
                    mods: ["cmd": Mod(subtitle: "Copy magnet link", arg: magnet), "alt": Mod(subtitle: "Open torrent page", arg: page)])
    }
    output(items, skipKnowledge: true)   // keep the chosen sort; Alfred would otherwise float previously opened results up
} catch {
    output([message("Search failed", "\(error) · apibay.org may be down or blocked on this network", icon: "warning.png")])
}
