// GIF Search (Giphy) in the native picker panel (PickerPanel.swift).
//   gif panel "<initial query>"   show the picker; prints Alfred JSON {arg, mode: paste|copy|link}
//   gif copy "<gif url>"          put a GIF on the clipboard as a file + GIF data (pastes animated)
import AppKit
import Foundation

renderBundledIcons([("icon.png", "photo.on.rectangle.angled", .systemPink)])

let args = CommandLine.arguments
let mode = args.count > 1 ? args[1] : "panel"
let arg = (args.count > 2 ? args[2] : "").trimmingCharacters(in: .whitespaces)

/// Downloads the GIF (cached) and puts it on the clipboard so chat apps paste it animated.
func copyGIF(_ link: String) throws {
    guard let url = URL(string: link) else { throw HTTPError.decode }
    let dir = cacheDir.appendingPathComponent("gifs")
    ensureDir(dir)
    let file = dir.appendingPathComponent(String(format: "%08x", stableHash(link)) + ".gif")
    if !FileManager.default.fileExists(atPath: file.path) { try fetch(url, timeout: 20).write(to: file) }
    let pb = NSPasteboard.general
    pb.clearContents()
    let item = NSPasteboardItem()
    item.setData(try Data(contentsOf: file), forType: NSPasteboard.PasteboardType("com.compuserve.gif"))
    item.setString(file.absoluteString, forType: .fileURL)
    pb.writeObjects([item])
}

if mode == "copy" {
    do { try copyGIF(arg); print("GIF copied", terminator: "") } catch { print("Couldn't download the GIF: \(error)", terminator: ""); exit(1) }
    exit(0)
}

struct Gif { let id, title, gif, preview, page: String }

func giphy(_ query: String, key: String) throws -> [Gif] {
    let rating = config("rating") ?? "pg-13"
    let endpoint = query.isEmpty
        ? "https://api.giphy.com/v1/gifs/trending?api_key=\(key)&limit=48&rating=\(rating)"
        : "https://api.giphy.com/v1/gifs/search?api_key=\(key)&q=\(urlEncode(query))&limit=48&rating=\(rating)"
    guard let o = try fetchJSON(URL(string: endpoint)!) as? [String: Any], let data = o["data"] as? [[String: Any]] else { throw HTTPError.decode }
    return data.compactMap { g in
        guard let images = g["images"] as? [String: Any] else { return nil }
        func url(_ k: String) -> String? { (images[k] as? [String: Any])?["url"] as? String }
        // "downsized" stays under 2 MB, fine for chat apps; previews use the light 200 px animated rendition.
        guard let gif = url("downsized") ?? url("original"),
              let preview = url("fixed_width_downsampled") ?? url("fixed_width") ?? url("fixed_width_still") else { return nil }
        let title = (g["title"] as? String ?? "").replacingOccurrences(of: " GIF", with: "")
        return Gif(id: g["id"] as? String ?? gif, title: title.isEmpty ? "Untitled GIF" : title, gif: gif, preview: preview, page: g["url"] as? String ?? gif)
    }
}

let key = config("giphy_key")
let o = PickerOptions()
o.columns = 4
o.visibleRows = 3
o.tileAspect = 0.75
o.placeholder = "Search GIFs"
o.initialQuery = arg
o.debounce = 0.35
o.hint = "↩ paste · ⌘↩ copy · ⌥↩ link · esc"
var gifsByID: [String: Gif] = [:]
let lock = NSLock()
o.search = { query, done in
    guard let key else { done([], "Add a free Giphy API key in Configure Workflow (developers.giphy.com)"); return }
    do {
        let gifs = try giphy(query, key: key)
        lock.lock(); for g in gifs { gifsByID[g.id] = g }; lock.unlock()
        done(gifs.map { PickerTile(id: $0.id, title: $0.title, subtitle: query.isEmpty ? "Trending" : "", imageURL: URL(string: $0.preview), payload: $0.id) },
             gifs.isEmpty ? "No GIFs for “\(query)”" : nil)
    } catch HTTPError.status(let code, _) where code == 401 || code == 403 {
        done([], "Giphy rejected the API key, check it in Configure Workflow")
    } catch {
        done([], "Giphy search failed: \(error)")
    }
}

runPicker(o) { result in
    guard let r = result else { exit(0) }
    lock.lock(); let g = gifsByID[r.tile.payload]; lock.unlock()
    guard let g else { exit(1) }
    if r.action == .alt { alfredOutput(arg: g.gif, mode: "link"); exit(0) }
    do { try copyGIF(g.gif) } catch { alfredOutput(arg: "Couldn't download the GIF", mode: "error"); exit(1) }
    alfredOutput(arg: g.gif, mode: r.action == .copy || config("autopaste") == "0" ? "copy" : "paste")
    exit(0)
}
