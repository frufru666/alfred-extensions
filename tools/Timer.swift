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

/// Parses "5m tea", "1h30", "90s", "25" (minutes), "1:30" (m:ss), "at 14:30 call mum", "pomo".
func parse(_ q: String) -> (secs: Double, label: String)? {
    let words = q.split(separator: " ").map(String.init)
    guard !words.isEmpty else { return nil }
    let lower = words.map { $0.lowercased() }
    if ["pomo", "pomodoro"].contains(lower[0]) { return (25 * 60, words.dropFirst().joined(separator: " ").nilIfEmpty ?? "Pomodoro") }
    if ["break", "shortbreak"].contains(lower[0]) { return (5 * 60, "Break") }
    if lower[0] == "longbreak" { return (15 * 60, "Long break") }
    if lower[0] == "at", words.count > 1 {
        guard let target = parseClockTime(words[1]) else { return nil }
        return (target.timeIntervalSinceNow, words.dropFirst(2).joined(separator: " ").nilIfEmpty ?? "Timer")
    }
    guard let (total, used) = parseDuration(words) else { return nil }
    return (total, words[used...].joined(separator: " ").nilIfEmpty ?? "Timer")
}

switch mode {
case "start":
    guard let d = arg.data(using: .utf8), let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
          let secs = o["secs"] as? Double else { exit(1) }
    let label = o["label"] as? String ?? "Timer"
    let t = Countdown(id: UUID().uuidString, label: label, end: Date().timeIntervalSince1970 + secs, duration: secs)
    var all = load(); all.append(t); save(all)
    spawnDetached(["wait", t.id])
    print("\(label) · \(humanDuration(secs)) · ends \(shortTime.string(from: Date(timeIntervalSince1970: t.end)))", terminator: "")

case "wait":
    while true {
        guard let t = load().first(where: { $0.id == arg }) else { exit(0) }   // cancelled
        let left = t.end - Date().timeIntervalSince1970
        if left <= 0 { break }
        Thread.sleep(forTimeInterval: min(left, 5))                             // wall-clock checks survive sleep/wake
    }
    runAlfredTrigger("done", argument: arg)

case "done":
    var all = load()
    let t = all.first { $0.id == arg }
    all.removeAll { $0.id == arg }
    save(all)
    print(t.map { "\($0.label) · \(humanDuration($0.duration))" } ?? "Timer finished", terminator: "")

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
        items.append(Item(uid: "new", title: "Start \(humanDuration(secs)) timer · \(label)", subtitle: "Ends at \(shortTime.string(from: end))",
                          arg: payload, icon: icon("start.png"), variables: ["action": "start"]))
    } else if !q.isEmpty {
        items.append(message("Couldn't read “\(q)”", "Try “5m tea”, “1h30 laundry”, “25”, “1:30”, “at 14:30 call” or “pomo”", icon: "hint.png"))
    }
    for t in all.sorted(by: { $0.end < $1.end }) {
        let left = t.end - now
        items.append(Item(uid: t.id, title: "\(clockDuration(left)) · \(t.label)", subtitle: "Ends at \(shortTime.string(from: Date(timeIntervalSince1970: t.end))) · Return to cancel",
                          arg: t.id, icon: icon("running.png"), variables: ["action": "cancel"]))
    }
    if q.isEmpty && all.isEmpty {
        for ex in ["5m tea", "1h30 laundry", "25", "at 14:30 call", "pomo"] {
            items.append(Item(title: "timer \(ex)", subtitle: "Example · Tab to use", valid: false, icon: icon("hint.png"), autocomplete: ex))
        }
    }
    output(items, rerun: all.isEmpty ? nil : 1, skipKnowledge: true)
}
