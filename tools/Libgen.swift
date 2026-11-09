// Library Genesis search for Alfred (libgen.li family of mirrors).
//   libgen search "<query> [epub|pdf|…]"
//   libgen download "<md5>" "<file name>"     downloads to ~/Downloads, prints the saved path
import Foundation

renderBundledIcons([
    ("icon.png", "books.vertical", .systemBrown),
    ("book.png", "book.closed", .systemBrown),
    ("hint.png", "lightbulb", .systemYellow),
    ("warning.png", "exclamationmark.triangle", .systemYellow),
])

let args = CommandLine.arguments
let mode = args.count > 1 ? args[1] : "search"
let arg = (args.count > 2 ? args[2] : "").trimmingCharacters(in: .whitespaces)
let mirrors = (config("mirror").map { [$0] } ?? []) + ["libgen.li", "libgen.la", "libgen.bz"]
let browserUA = ["User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"]
let formats: Set<String> = ["epub", "pdf", "mobi", "azw3", "djvu", "fb2", "txt", "rtf", "doc", "docx", "cbr", "cbz"]

func clean(_ html: String) -> String {
    var s = html.replacingOccurrences(of: "<br>", with: " ").replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
    for (a, b) in [("&amp;", "&"), ("&quot;", "\""), ("&#039;", "'"), ("&#39;", "'"), ("&lt;", "<"), ("&gt;", ">"), ("&nbsp;", " ")] {
        s = s.replacingOccurrences(of: a, with: b)
    }
    return s.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
}

func firstMatch(_ pattern: String, in s: String, group: Int = 1) -> String? {
    guard let re = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]),
          let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)), let r = Range(m.range(at: group), in: s) else { return nil }
    return String(s[r])
}

/// Tries each mirror until one answers.
func fetchHTML(_ path: String) throws -> (String, String) {
    var lastError: Error = HTTPError.transport("No mirror reachable")
    for m in mirrors {
        do {
            let data = try fetch(URL(string: "https://\(m)/\(path)")!, headers: browserUA, timeout: 10)
            return (String(decoding: data, as: UTF8.self), m)
        } catch { lastError = error }
    }
    throw lastError
}

func safeFileName(_ s: String) -> String {
    String(s.map { "/:\\?%*|\"<>".contains($0) ? "-" : $0 }.prefix(150)).trimmingCharacters(in: .whitespaces)
}

if mode == "download" {
    let md5 = arg, name = args.count > 3 ? args[3] : arg
    do {
        let (page, mirror) = try fetchHTML("ads.php?md5=\(md5)")
        guard let get = firstMatch(#"href="(get\.php\?md5=[^"]+)""#, in: page)?.replacingOccurrences(of: "&amp;", with: "&") else {
            print("Couldn't find a download link", terminator: ""); exit(1)
        }
        let data = try fetch(URL(string: "https://\(mirror)/\(get)")!, headers: browserUA, timeout: 300)
        let dir = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
        var dest = dir.appendingPathComponent(safeFileName(name))
        var n = 2
        while FileManager.default.fileExists(atPath: dest.path) {
            dest = dir.appendingPathComponent("\(dest.deletingPathExtension().lastPathComponent.replacingOccurrences(of: #" \(\d+\)$"#, with: "", options: .regularExpression)) (\(n)).\(dest.pathExtension)")
            n += 1
        }
        try data.write(to: dest)
        print(dest.path, terminator: "")
    } catch {
        print("Download failed: \(error)", terminator: ""); exit(1)
    }
    exit(0)
}

// MARK: - Search

if arg.isEmpty {
    output([message("Search Library Genesis", "Title, author, ISBN or series · end with a format to filter, e.g. “dune epub” · ↩ download page · ⌘↩ download to ~/Downloads", icon: "hint.png")])
    exit(0)
}

var words = arg.split(separator: " ").map(String.init)
var format: String?
if let last = words.last?.lowercased(), formats.contains(last), words.count > 1 { format = last; words.removeLast() }
let q = words.joined(separator: " ")

do {
    let path = "index.php?req=\(urlEncode(q))&columns%5B%5D=t&columns%5B%5D=a&columns%5B%5D=s&columns%5B%5D=y&columns%5B%5D=p&columns%5B%5D=i"
        + "&objects%5B%5D=f&topics%5B%5D=l&topics%5B%5D=f&res=50&filesuns=all"
    let (html, mirror) = try fetchHTML(path)
    guard let tableStart = html.range(of: "id=\"tablelibgen\"") else {
        output([message("No books for “\(q)”", "", icon: "hint.png")]); exit(0)
    }
    let table = String(html[tableStart.lowerBound...])
    let rowRe = try NSRegularExpression(pattern: #"<tr>(.*?)</tr>"#, options: .dotMatchesLineSeparators)
    let cellRe = try NSRegularExpression(pattern: #"<td[^>]*>(.*?)</td>"#, options: .dotMatchesLineSeparators)
    var items: [Item] = []
    for rm in rowRe.matches(in: table, range: NSRange(table.startIndex..., in: table)) {
        let row = String(table[Range(rm.range(at: 1), in: table)!])
        let cells = cellRe.matches(in: row, range: NSRange(row.startIndex..., in: row)).map { String(row[Range($0.range(at: 1), in: row)!]) }
        guard cells.count >= 9, let md5 = firstMatch(#"md5=([0-9a-fA-F]{32})"#, in: cells[8]) else { continue }
        let ext = clean(cells[7]).lowercased()
        if let f = format, ext != f { continue }
        let title = firstMatch(#"href="edition\.php\?id=\d+">(.*?)</a>"#, in: cells[0]).map(clean) ?? clean(cells[0])
        let series = firstMatch(#"<b>(.*?)</b>"#, in: cells[0]).map(clean)
        let authors = clean(cells[1]).replacingOccurrences(of: #"\((aut|ed|trl|ill)\)"#, with: "", options: .regularExpression)
        let year = clean(cells[3]).split(separator: ";").first.map(String.init) ?? ""
        let lang = clean(cells[4]), fileSize = clean(cells[6])
        let meta = [authors.isEmpty ? nil : String(authors.prefix(60)), year.isEmpty ? nil : year, lang.isEmpty ? nil : lang,
                    ext.uppercased(), fileSize, series.map { "Series: \($0)" }].compactMap { $0 }
        let page = "https://\(mirror)/ads.php?md5=\(md5)"
        let firstAuthor = authors.split(separator: ";").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
        let fileName = (firstAuthor.isEmpty ? "" : "\(firstAuthor) - ") + "\(title).\(ext)"
        items.append(Item(uid: md5, title: title.isEmpty ? "(untitled)" : title, subtitle: meta.joined(separator: " · "), arg: page,
                          icon: icon("book.png"), quicklookurl: page, text: ItemText(copy: title, largetype: title),
                          mods: ["cmd": Mod(subtitle: "Download \(ext.uppercased()) (\(fileSize)) to ~/Downloads", arg: md5, variables: ["filename": fileName])]))
        if items.count >= 30 { break }
    }
    output(items.isEmpty ? [message("No \(format.map { "\($0.uppercased()) " } ?? "")books for “\(q)”", "", icon: "hint.png")] : items)
} catch {
    output([message("Library Genesis is unreachable", "\(error) · set another mirror in Configure Workflow", icon: "warning.png")])
}
