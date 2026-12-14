// Shared helpers for this repo's Alfred workflow helpers.
// Compiled together with each workflow's own Swift file by tools/alfredkit.py.
import AppKit
import Foundation

// MARK: - Environment

let env = ProcessInfo.processInfo.environment
/// Outside Alfred (debugging in Terminal) the bundle ID comes from the workflow's own info.plist in the cwd.
let bundleID = env["alfred_workflow_bundleid"]
    ?? (NSDictionary(contentsOfFile: "info.plist")?["bundleid"] as? String) ?? "com.phylyp.dev"
let cacheDir = URL(fileURLWithPath: env["alfred_workflow_cache"] ?? NSHomeDirectory() + "/Library/Caches/com.runningwithcrayons.Alfred/Workflow Data/" + bundleID)
let dataDir = URL(fileURLWithPath: env["alfred_workflow_data"] ?? NSHomeDirectory() + "/Library/Application Support/Alfred/Workflow Data/" + bundleID)

/// Workflow configuration variable (Alfred's Configure Workflow sheet), trimmed; nil when empty.
func config(_ name: String) -> String? {
    guard let v = env[name]?.trimmingCharacters(in: .whitespacesAndNewlines), !v.isEmpty else { return nil }
    return v
}

func ensureDir(_ url: URL) { try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true) }

// MARK: - Alfred items

struct Icon: Encodable {
    var path: String
    var type: String? = nil
}

struct Mod: Encodable {
    var subtitle: String? = nil
    var arg: String? = nil
    var valid: Bool? = nil
    var variables: [String: String]? = nil
}

struct ItemText: Encodable {
    var copy: String? = nil
    var largetype: String? = nil
}

struct Item: Encodable {
    var uid: String? = nil
    var title: String
    var subtitle: String
    var arg: String? = nil
    var valid = true
    var icon: [String: String]? = nil
    var match: String? = nil
    var autocomplete: String? = nil
    var quicklookurl: String? = nil
    var text: ItemText? = nil
    var mods: [String: Mod]? = nil
    var variables: [String: String]? = nil
}

func icon(_ path: String) -> [String: String] { ["path": path] }

/// Writes Script Filter JSON. `rerun` (0.1–5 s) makes Alfred re-run the script, e.g. for live countdowns.
func output(_ items: [Item], rerun: Double? = nil, variables: [String: String]? = nil, skipKnowledge: Bool = false) {
    struct Out: Encodable {
        var items: [Item]
        var rerun: Double?
        var variables: [String: String]?
        var skipknowledge: Bool?
    }
    let data = try! JSONEncoder().encode(Out(items: items, rerun: rerun, variables: variables, skipknowledge: skipKnowledge ? true : nil))
    FileHandle.standardOutput.write(data)
}

/// A single non-actionable row, for hints and errors.
func message(_ title: String, _ subtitle: String = "", icon path: String = "icon.png") -> Item {
    Item(title: title, subtitle: subtitle, valid: false, icon: icon(path))
}

// MARK: - Icons

/// Renders an SF Symbol to a square PNG. Used at build time for bundled icons.
func renderIcon(symbol: String, color: NSColor, to url: URL, size: CGFloat = 128) {
    guard let base = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) else {
        FileHandle.standardError.write("missing SF Symbol \(symbol)\n".data(using: .utf8)!); return
    }
    let config = NSImage.SymbolConfiguration(pointSize: size * 0.62, weight: .medium)
        .applying(NSImage.SymbolConfiguration(paletteColors: [color]))
    guard let img = base.withSymbolConfiguration(config) else { return }
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size), bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = img.size, r = NSRect(x: (size - s.width) / 2, y: (size - s.height) / 2, width: s.width, height: s.height)
    img.draw(in: r)
    NSGraphicsContext.restoreGraphicsState()
    ensureDir(url.deletingLastPathComponent())
    try? rep.representation(using: .png, properties: [:])?.write(to: url)
}

/// Handles `render-icons <dir>` so every helper can bake its bundled icons at build time.
func renderBundledIcons(_ icons: [(String, String, NSColor)]) {
    let args = CommandLine.arguments
    guard args.count >= 3, args[1] == "render-icons" else { return }
    let dir = URL(fileURLWithPath: args[2])
    for (file, symbol, color) in icons { renderIcon(symbol: symbol, color: color, to: dir.appendingPathComponent(file)) }
    exit(0)
}

// MARK: - Networking

enum HTTPError: Error, CustomStringConvertible {
    case status(Int, String), transport(String), decode
    var description: String {
        switch self {
        case .status(let c, _): return "HTTP \(c)"
        case .transport(let m): return m
        case .decode: return "Unexpected response"
        }
    }
}

let userAgent = "AlfredWorkflow/1.0 (+https://www.alfredapp.com)"

/// Synchronous HTTP request. Script Filters are short-lived processes, so blocking is fine.
func fetch(_ url: URL, method: String = "GET", headers: [String: String] = [:], body: Data? = nil, timeout: TimeInterval = 8) throws -> Data {
    var req = URLRequest(url: url, timeoutInterval: timeout)
    req.httpMethod = method
    req.httpBody = body
    req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
    for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
    var result: Swift.Result<Data, Error> = .failure(HTTPError.transport("No response"))
    let sem = DispatchSemaphore(value: 0)
    URLSession.shared.dataTask(with: req) { data, resp, err in
        defer { sem.signal() }
        if let err = err { result = .failure(HTTPError.transport(err.localizedDescription)); return }
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        let data = data ?? Data()
        result = (200..<300).contains(code) ? .success(data) : .failure(HTTPError.status(code, String(decoding: data.prefix(300), as: UTF8.self)))
    }.resume()
    sem.wait()
    return try result.get()
}

func fetchJSON(_ url: URL, headers: [String: String] = [:], timeout: TimeInterval = 8) throws -> Any {
    let data = try fetch(url, headers: headers, timeout: timeout)
    guard let obj = try? JSONSerialization.jsonObject(with: data) else { throw HTTPError.decode }
    return obj
}

func urlEncode(_ s: String) -> String {
    var allowed = CharacterSet.urlQueryAllowed
    allowed.remove(charactersIn: "&+=?#/")
    return s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s
}

/// Downloads remote images into the cache in parallel and returns local paths (nil where a download failed).
/// Files are keyed by URL, so repeat searches are instant.
func cachedImages(_ urls: [String?], folder: String = "thumbs", timeout: TimeInterval = 5) -> [String?] {
    let dir = cacheDir.appendingPathComponent(folder)
    ensureDir(dir)
    var paths = [String?](repeating: nil, count: urls.count)
    let lock = NSLock()
    DispatchQueue.concurrentPerform(iterations: urls.count) { i in
        guard let s = urls[i], let u = URL(string: s) else { return }
        let ext = u.pathExtension.isEmpty ? "jpg" : u.pathExtension
        let file = dir.appendingPathComponent(String(format: "%08x", stableHash(s)) + "." + ext)
        if !FileManager.default.fileExists(atPath: file.path) {
            guard let data = try? fetch(u, timeout: timeout), !data.isEmpty else { return }
            try? data.write(to: file)
        }
        lock.lock(); paths[i] = file.path; lock.unlock()
    }
    return paths
}

/// FNV-1a: stable across runs (Swift's hashValue is randomised per process).
func stableHash(_ s: String) -> UInt32 {
    var h: UInt32 = 2166136261
    for b in s.utf8 { h = (h ^ UInt32(b)) &* 16777619 }
    return h
}

// MARK: - Durations and times (shared by Timer and Focus)

private let durationUnits: Set = ["h", "hr", "hrs", "hour", "hours", "m", "min", "mins", "minute", "minutes",
                                  "s", "sec", "secs", "second", "seconds"]

/// Reads a duration from the leading words: "1h", "30m", "1h30m", "90", "1:30" (m:ss), "5 min".
/// Bare numbers are minutes. Returns the seconds and how many words it consumed.
func parseDuration(_ words: [String]) -> (secs: Double, used: Int)? {
    let lower = words.map { $0.lowercased() }
    var total = 0.0, used = 0
    let unitRe = try! NSRegularExpression(pattern: #"(\d+(?:[.,]\d+)?)\s*(h|hr|hrs|hour|hours|m|min|mins|minute|minutes|s|sec|secs|second|seconds)?"#)
    while used < words.count {
        let w = lower[used]
        if w.contains(":") {
            let p = w.split(separator: ":").compactMap { Double($0) }
            guard p.count == w.split(separator: ":").count, p.count >= 2 else { break }
            total += p.count == 3 ? p[0] * 3600 + p[1] * 60 + p[2] : p[0] * 60 + p[1]
            used += 1; continue
        }
        if used > 0, durationUnits.contains(w) { used += 1; continue }        // the unit of "5 min"
        let ns = w as NSString
        let matches = unitRe.matches(in: w, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty, matches.map({ $0.range.length }).reduce(0, +) == ns.length else { break }
        for m in matches {
            let v = Double(ns.substring(with: m.range(at: 1)).replacingOccurrences(of: ",", with: "."))!
            var unit = m.range(at: 2).location != NSNotFound ? ns.substring(with: m.range(at: 2)) : ""
            if unit.isEmpty, used + 1 < words.count { unit = lower[used + 1] }   // "5 min"
            switch unit.first {
            case "h": total += v * 3600
            case "s": total += v
            default: total += v * 60
            }
        }
        used += 1
    }
    return total > 0 && used > 0 ? (total, used) : nil
}

/// The next occurrence of a clock time: "14:30", "9pm", "9:15am". Tomorrow if it has already passed today.
func parseClockTime(_ token: String) -> Date? {
    let t = token.lowercased()
    let re = try! NSRegularExpression(pattern: #"^(\d{1,2})(?::(\d{2}))?\s*(am|pm)?$"#)
    guard let m = re.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) else { return nil }
    let ns = t as NSString
    var h = Int(ns.substring(with: m.range(at: 1)))!
    let min = m.range(at: 2).location != NSNotFound ? Int(ns.substring(with: m.range(at: 2)))! : 0
    if m.range(at: 3).location != NSNotFound {
        let ap = ns.substring(with: m.range(at: 3))
        if ap == "pm" && h < 12 { h += 12 }
        if ap == "am" && h == 12 { h = 0 }
    }
    guard h < 24, min < 60 else { return nil }
    let cal = Calendar.current
    var target = cal.date(bySettingHour: h, minute: min, second: 0, of: Date())!
    if target <= Date() { target = cal.date(byAdding: .day, value: 1, to: target)! }
    return target
}

/// "1 h 30 min", "20 min", "45 s". Seconds only show for durations under an hour.
func humanDuration(_ secs: Double) -> String {
    let s = Int(secs.rounded()), h = s / 3600, m = s % 3600 / 60, sec = s % 60
    var parts: [String] = []
    if h > 0 { parts.append("\(h) h") }
    if m > 0 { parts.append("\(m) min") }
    if (sec > 0 && h == 0) || parts.isEmpty { parts.append("\(sec) s") }
    return parts.joined(separator: " ")
}

/// Countdown clock: "4:05", "1:02:00".
func clockDuration(_ secs: Double) -> String {
    let s = max(0, Int(secs.rounded(.up)))
    let h = s / 3600, m = s % 3600 / 60, sec = s % 60
    return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%d:%02d", m, sec)
}

/// Locale short time, e.g. "14:30" or "2:30 PM".
let shortTime: DateFormatter = { let f = DateFormatter(); f.dateStyle = .none; f.timeStyle = .short; return f }()

extension String { var nilIfEmpty: String? { isEmpty ? nil : self } }

/// Starts this helper again as `<binary> <args…>`, detached so it outlives the Alfred script that spawned it.
func spawnDetached(_ args: [String]) {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/nohup")
    p.arguments = [CommandLine.arguments[0]] + args
    p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice; p.standardInput = FileHandle.nullDevice
    try? p.run()
}

/// Calls one of this workflow's External Triggers. Times out instead of hanging on an Apple Events prompt.
func runAlfredTrigger(_ trigger: String, argument: String) {
    let esc = argument.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    let script = "tell application id \"com.runningwithcrayons.Alfred\" to run trigger \"\(trigger)\" in workflow \"\(bundleID)\" with argument \"\(esc)\""
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
    p.arguments = ["-e", script]
    try? p.run()
    let deadline = Date().addingTimeInterval(20)
    while p.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.2) }
    if p.isRunning { p.terminate() }
}

// MARK: - Formatting

/// Human number: up to `digits` decimals, trailing zeros dropped, thin grouping.
func fmt(_ v: Double, digits: Int = 4, grouping: Bool = true) -> String {
    if v.isNaN { return "—" }
    if v.isInfinite { return v > 0 ? "∞" : "−∞" }
    let f = NumberFormatter()
    f.locale = Locale(identifier: "en_US")
    f.numberStyle = .decimal
    f.usesGroupingSeparator = grouping
    f.maximumFractionDigits = abs(v) >= 1 || v == 0 ? digits : max(digits, significantDecimals(v))
    f.minimumFractionDigits = 0
    var s = f.string(from: NSNumber(value: v)) ?? String(v)
    if s == "-0" { s = "0" }
    return s.replacingOccurrences(of: "-", with: "−")
}

/// Plain machine-friendly number for copying (no grouping, ASCII minus).
func plain(_ v: Double, digits: Int = 6) -> String {
    fmt(v, digits: digits, grouping: false).replacingOccurrences(of: "−", with: "-")
}

private func significantDecimals(_ v: Double) -> Int {
    // Enough decimals to show 3 significant digits of small numbers like 0.000123.
    let mag = Int(floor(log10(abs(v))))
    return min(12, -mag + 2)
}

/// Lenient number parser: accepts 1,234.5 · 1 234,5 · 1.234,5 · 12k · 1.5m · unicode minus.
func parseNumber(_ raw: String) -> Double? {
    var s = raw.trimmingCharacters(in: .whitespaces).lowercased()
        .replacingOccurrences(of: "−", with: "-").replacingOccurrences(of: "\u{202F}", with: "")
        .replacingOccurrences(of: "\u{00A0}", with: "").replacingOccurrences(of: "_", with: "")
    var mult = 1.0
    if let last = s.last, let m = ["k": 1e3, "m": 1e6, "b": 1e9][String(last)], s.count > 1 { mult = m; s.removeLast() }
    let commas = s.filter { $0 == "," }.count, dots = s.filter { $0 == "." }.count
    if commas > 0 && dots > 0 {
        // Whichever separator comes last is the decimal one.
        if s.lastIndex(of: ",")! > s.lastIndex(of: ".")! { s = s.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".") }
        else { s = s.replacingOccurrences(of: ",", with: "") }
    } else if commas == 1, let r = s.split(separator: ",").last, r.count != 3 {
        s = s.replacingOccurrences(of: ",", with: ".")      // European decimal comma: 12,5
    } else {
        s = s.replacingOccurrences(of: ",", with: "")       // grouping: 1,234,567
    }
    s = s.replacingOccurrences(of: " ", with: "")
    guard let v = Double(s) else { return nil }
    return v * mult
}
