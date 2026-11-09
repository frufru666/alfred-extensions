// Timers for Alfred.
//   timer list "<query>"   Script Filter: parse a new timer + show running ones (live countdown)
//   timer start "<json>"   start a timer, spawns `timer wait <id>` in the background
//   timer wait <id>        background: sleeps until the end time (wall clock), then calls Alfred's "done" trigger
//   timer done <id>        prints the label for the notification and forgets the timer
//   timer cancel <id>
import Foundation

renderBundledIcons([
    ("icon.png", "timer", .systemOrange),
    ("start.png", "play.circle.fill", .systemOrange),
    ("running.png", "hourglass", .systemOrange),
    ("hint.png", "lightbulb", .systemYellow),
])

struct Countdown: Codable { var id: String; var label: String; var end: Double; var duration: Double }

let args = CommandLine.arguments
let mode = args.count > 1 ? args[1] : "list"
let arg = args.count > 2 ? args[2] : ""
let store = dataDir.appendingPathComponent("timers.json")

func load() -> [Countdown] {
    guard let d = try? Data(contentsOf: store), let t = try? JSONDecoder().decode([Countdown].self, from: d) else { return [] }
    return t
}
func save(_ t: [Countdown]) {
    ensureDir(dataDir)
    try? JSONEncoder().encode(t).write(to: store, options: .atomic)
}

func clock(_ secs: Double) -> String {
    let s = max(0, Int(secs.rounded(.up)))
    let h = s / 3600, m = s % 3600 / 60, sec = s % 60
    return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%d:%02d", m, sec)
}
func human(_ secs: Double) -> String {
    let s = Int(secs.rounded()), h = s / 3600, m = s % 3600 / 60, sec = s % 60
    var parts: [String] = []
    if h > 0 { parts.append("\(h) h") }
    if m > 0 { parts.append("\(m) min") }
    if (sec > 0 && h == 0) || parts.isEmpty { parts.append("\(sec) s") }   // seconds only matter for short timers
    return parts.joined(separator: " ")
}
let timeFormat: DateFormatter = { let f = DateFormatter(); f.dateStyle = .none; f.timeStyle = .short; return f }()

/// Parses "5m tea", "1h30", "90s", "25" (minutes), "1:30" (m:ss), "at 14:30 call mum", "pomo".
func parse(_ q: String) -> (secs: Double, label: String)? {
    let words = q.split(separator: " ").map(String.init)
    guard !words.isEmpty else { return nil }
    let lower = words.map { $0.lowercased() }
    if ["pomo", "pomodoro"].contains(lower[0]) { return (25 * 60, words.dropFirst().joined(separator: " ").nilIfEmpty ?? "Pomodoro") }
    if ["break", "shortbreak"].contains(lower[0]) { return (5 * 60, "Break") }
    if lower[0] == "longbreak" { return (15 * 60, "Long break") }

    // Absolute time: "at 14:30", "at 9pm", "14:30" when preceded by "at"
    if lower[0] == "at", words.count > 1 {
        let t = lower[1]
        let re = try! NSRegularExpression(pattern: #"^(\d{1,2})(?::(\d{2}))?\s*(am|pm)?$"#)
        if let m = re.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) {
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
            return (target.timeIntervalSinceNow, words.dropFirst(2).joined(separator: " ").nilIfEmpty ?? "Timer")
        }
        return nil
    }

    // Duration: consume leading tokens that look like durations ("1h", "30m", "1h30m", "90", "1:30", "5 min").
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
        // a bare unit word following a number: "5 min"
        if used > 0, ["h", "hr", "hrs", "hour", "hours", "m", "min", "mins", "minute", "minutes", "s", "sec", "secs", "second", "seconds"].contains(w) { used += 1; continue }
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
            default: total += v * 60                                                  // bare numbers are minutes
            }
        }
        used += 1
    }
    guard total > 0, used > 0 else { return nil }
    return (total, words[used...].joined(separator: " ").nilIfEmpty ?? "Timer")
}

extension String { var nilIfEmpty: String? { isEmpty ? nil : self } }

func spawnWaiter(_ id: String) {
    // Detached so it outlives this script: Alfred only waits for the script's own stdout.
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/nohup")
    p.arguments = [CommandLine.arguments[0], "wait", id]
    p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice; p.standardInput = FileHandle.nullDevice
    try? p.run()
}

switch mode {
case "start":
    guard let d = arg.data(using: .utf8), let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
          let secs = o["secs"] as? Double else { exit(1) }
    let label = o["label"] as? String ?? "Timer"
    let t = Countdown(id: UUID().uuidString, label: label, end: Date().timeIntervalSince1970 + secs, duration: secs)
    var all = load(); all.append(t); save(all)
    spawnWaiter(t.id)
    print("\(label) · \(human(secs)) · ends \(timeFormat.string(from: Date(timeIntervalSince1970: t.end)))", terminator: "")

case "wait":
    while true {
        guard let t = load().first(where: { $0.id == arg }) else { exit(0) }   // cancelled
        let left = t.end - Date().timeIntervalSince1970
        if left <= 0 { break }
        Thread.sleep(forTimeInterval: min(left, 5))                             // wall-clock checks survive sleep/wake
    }
    let script = "tell application id \"com.runningwithcrayons.Alfred\" to run trigger \"done\" in workflow \"\(bundleID)\" with argument \"\(arg)\""
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
    p.arguments = ["-e", script]
    try? p.run()
    let deadline = Date().addingTimeInterval(20)                                // never hang on an AppleEvent prompt
    while p.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.2) }
    if p.isRunning { p.terminate() }

case "done":
    var all = load()
    let t = all.first { $0.id == arg }
    all.removeAll { $0.id == arg }
    save(all)
    print(t.map { "\($0.label) · \(human($0.duration))" } ?? "Timer finished", terminator: "")

case "cancel":
    var all = load(); all.removeAll { $0.id == arg }; save(all)
    print("Timer cancelled", terminator: "")

default: // list
    let now = Date().timeIntervalSince1970
    var all = load()
    let stale = all.filter { $0.end < now - 60 }                                 // waiter died (reboot); drop silently
    if !stale.isEmpty { all.removeAll { t in stale.contains { $0.id == t.id } }; save(all) }
    var items: [Item] = []
    let q = arg.trimmingCharacters(in: .whitespaces)
    if let (secs, label) = parse(q) {
        let end = Date().addingTimeInterval(secs)
        let payload = String(data: try! JSONSerialization.data(withJSONObject: ["secs": secs, "label": label]), encoding: .utf8)!
        items.append(Item(uid: "new", title: "Start \(human(secs)) timer · \(label)", subtitle: "Ends at \(timeFormat.string(from: end))",
                          arg: payload, icon: icon("start.png"), variables: ["action": "start"]))
    } else if !q.isEmpty {
        items.append(message("Couldn't read “\(q)”", "Try “5m tea”, “1h30 laundry”, “25”, “1:30”, “at 14:30 call” or “pomo”", icon: "hint.png"))
    }
    for t in all.sorted(by: { $0.end < $1.end }) {
        let left = t.end - now
        items.append(Item(uid: t.id, title: "\(clock(left)) · \(t.label)", subtitle: "Ends at \(timeFormat.string(from: Date(timeIntervalSince1970: t.end))) · Return to cancel",
                          arg: t.id, icon: icon("running.png"), variables: ["action": "cancel"]))
    }
    if q.isEmpty && all.isEmpty {
        for ex in ["5m tea", "1h30 laundry", "25", "at 14:30 call", "pomo"] {
            items.append(Item(title: "timer \(ex)", subtitle: "Example · Tab to use", valid: false, icon: icon("hint.png"), autocomplete: ex))
        }
    }
    output(items, rerun: all.isEmpty ? nil : 1, skipKnowledge: true)
}
