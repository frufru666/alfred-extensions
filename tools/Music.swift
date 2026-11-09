// Discogs + Bandcamp search for Alfred, results inline with cover art.
//   music all "<query>" | music discogs "<query>" | music bandcamp "<query>"
import Foundation

renderBundledIcons([
    ("icon.png", "opticaldisc", .systemIndigo),
    ("artist.png", "person.crop.circle", .systemIndigo),
    ("release.png", "opticaldisc", .systemIndigo),
    ("label.png", "building.columns", .systemIndigo),
    ("track.png", "music.note", .systemTeal),
    ("album.png", "square.stack", .systemTeal),
    ("hint.png", "lightbulb", .systemYellow),
    ("warning.png", "exclamationmark.triangle", .systemYellow),
])

let args = CommandLine.arguments
let mode = args.count > 1 ? args[1] : "all"
let query = (args.count > 2 ? args[2] : "").trimmingCharacters(in: .whitespaces)
let token = config("discogs_token")

struct Hit { var item: Item; var thumb: String? }

// MARK: - Discogs

func discogs(_ q: String, limit: Int) throws -> [Hit] {
    var headers: [String: String] = [:]
    if let t = token { headers["Authorization"] = "Discogs token=\(t)" }
    let url = URL(string: "https://api.discogs.com/database/search?q=\(urlEncode(q))&per_page=\(limit * 2)")!
    guard let o = try fetchJSON(url, headers: headers) as? [String: Any], let results = o["results"] as? [[String: Any]] else { throw HTTPError.decode }
    var seenMasters = Set<Int>()
    var hits: [Hit] = []
    for r in results {
        let type = r["type"] as? String ?? ""
        let masterID = r["master_id"] as? Int ?? 0
        if type == "master" { seenMasters.insert(r["id"] as? Int ?? 0) }
        if type == "release", masterID != 0 {
            if seenMasters.contains(masterID) { continue }                                 // one row per album, not per pressing
            seenMasters.insert(masterID)
        }
        let title = (r["title"] as? String ?? "").replacingOccurrences(of: " - ", with: " – ")
        let page = "https://www.discogs.com" + (r["uri"] as? String ?? "")
        var meta: [String] = []
        switch type {
        case "artist": meta = ["Artist"]
        case "label": meta = ["Label"]
        default:
            meta.append(type == "master" ? "Master" : "Release")
            if let y = r["year"] as? String, !y.isEmpty { meta.append(y) }
            if let l = (r["label"] as? [String])?.first { meta.append(l) }
            if let f = r["format"] as? [String], !f.isEmpty { meta.append(Array(NSOrderedSet(array: f).array as! [String]).prefix(3).joined(separator: ", ")) }
            if let c = r["country"] as? String, !c.isEmpty { meta.append(c) }
        }
        let iconFile = type == "artist" ? "artist.png" : type == "label" ? "label.png" : "release.png"
        let market = type == "master" ? "https://www.discogs.com/sell/list?master_id=\(r["id"] as? Int ?? 0)"
                   : type == "release" ? "https://www.discogs.com/sell/release/\(r["id"] as? Int ?? 0)" : page
        let thumb = (r["thumb"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        let item = Item(uid: "dg-\(type)-\(r["id"] as? Int ?? 0)", title: title, subtitle: "Discogs · " + meta.joined(separator: " · "),
                        arg: page, icon: icon(iconFile), quicklookurl: page, text: ItemText(copy: title, largetype: title),
                        mods: ["cmd": Mod(subtitle: "Search Bandcamp for “\(title)”", arg: "https://bandcamp.com/search?q=\(urlEncode(title))"),
                               "alt": Mod(subtitle: type == "artist" || type == "label" ? "Open on Discogs" : "Buy on the Discogs marketplace", arg: market)])
        hits.append(Hit(item: item, thumb: thumb))
        if hits.count >= limit { break }
    }
    return hits
}

// MARK: - Bandcamp

func bandcamp(_ q: String, limit: Int) throws -> [Hit] {
    let body = try JSONSerialization.data(withJSONObject: ["search_text": q, "search_filter": "", "full_page": false, "fan_id": NSNull()])
    let data = try fetch(URL(string: "https://bandcamp.com/api/bcsearch_public_api/1/autocomplete_elastic")!, method: "POST",
                         headers: ["Content-Type": "application/json"], body: body)
    guard let o = try JSONSerialization.jsonObject(with: data) as? [String: Any],
          let results = (o["auto"] as? [String: Any])?["results"] as? [[String: Any]] else { throw HTTPError.decode }
    var hits: [Hit] = []
    for r in results {
        let type = r["type"] as? String ?? ""
        let name = r["name"] as? String ?? ""
        let band = r["band_name"] as? String ?? ""
        let url = r["item_url_path"] as? String ?? r["item_url_root"] as? String ?? ""
        guard !name.isEmpty, !url.isEmpty else { continue }
        var sub: String
        var iconFile = "album.png"
        switch type {
        case "a": sub = "Album by \(band)"
        case "t": sub = "Track by \(band)" + ((r["album_name"] as? String).map { " · from \($0)" } ?? ""); iconFile = "track.png"
        case "b": sub = (r["location"] as? String).flatMap { $0.isEmpty ? nil : "Artist · \($0)" } ?? "Artist"; iconFile = "artist.png"
        case "l": sub = "Label"; iconFile = "label.png"
        default: sub = band
        }
        if let tags = r["tag_names"] as? [String], !tags.isEmpty { sub += " · " + tags.prefix(3).joined(separator: ", ") }
        let full = type == "a" || type == "t" ? "\(band) – \(name)" : name
        let item = Item(uid: "bc-\(type)-\(r["id"] as? Int ?? 0)", title: name, subtitle: "Bandcamp · " + sub, arg: url,
                        icon: icon(iconFile), quicklookurl: url, text: ItemText(copy: full, largetype: full),
                        mods: ["cmd": Mod(subtitle: "Search Discogs for “\(full)”", arg: "https://www.discogs.com/search/?q=\(urlEncode(full))&type=all"),
                               "alt": Mod(subtitle: "Open on Bandcamp", arg: url)])
        // Album/track art lives under /img/a<id>; the API's "img" omits the "a" (artist photos don't need it).
        var img = r["img"] as? String
        if type == "a" || type == "t", let i = img, !i.contains("/img/a") { img = i.replacingOccurrences(of: "/img/", with: "/img/a") }
        hits.append(Hit(item: item, thumb: img))
        if hits.count >= limit { break }
    }
    return hits
}

// MARK: - Main

if query.isEmpty {
    let what = mode == "discogs" ? "Discogs" : mode == "bandcamp" ? "Bandcamp" : "Discogs and Bandcamp"
    output([message("Search \(what)", "Artist, album, track or label · ↩ open · ⌘↩ search the other site\(token == nil && mode != "bandcamp" ? " · add a Discogs token in Configure Workflow for cover art" : "")", icon: "hint.png")])
    exit(0)
}

var dHits: [Hit] = [], bHits: [Hit] = []
var errors: [String] = []
let group = DispatchGroup()
let lock = NSLock()
if mode != "bandcamp" {
    group.enter()
    DispatchQueue.global().async {
        do { let h = try discogs(query, limit: mode == "all" ? 8 : 15); lock.lock(); dHits = h; lock.unlock() }
        catch { lock.lock(); errors.append("Discogs: \(error)"); lock.unlock() }
        group.leave()
    }
}
if mode != "discogs" {
    group.enter()
    DispatchQueue.global().async {
        do { let h = try bandcamp(query, limit: mode == "all" ? 8 : 15); lock.lock(); bHits = h; lock.unlock() }
        catch { lock.lock(); errors.append("Bandcamp: \(error)"); lock.unlock() }
        group.leave()
    }
}
group.wait()

// Interleave so both sources are visible without scrolling.
var hits: [Hit] = []
for i in 0..<max(dHits.count, bHits.count) {
    if i < dHits.count { hits.append(dHits[i]) }
    if i < bHits.count { hits.append(bHits[i]) }
}
let thumbs = cachedImages(hits.map(\.thumb))
var items = hits.enumerated().map { i, h -> Item in
    var it = h.item
    if let p = thumbs[i] { it.icon = icon(p) }
    return it
}
for e in errors { items.append(message(e, e.contains("429") ? "Rate limited, wait a moment" : "Check your connection", icon: "warning.png")) }
if items.isEmpty { items = [message("No results for “\(query)”", "", icon: "hint.png")] }
output(items)
