// Focus modes for Alfred.
//   focus list "<query>"   Script Filter: "dnd 20m", "work 1h then personal", "reading until 14:30", "off"
//   focus run "<json>"     {"focus": name|null(off), "secs": n?, "then": name|null?} turns a Focus on/off,
//                          and for timed ones spawns `focus wait <id>` to make the next switch
//   focus wait <id>        background: sleeps until the end (wall clock), then switches and notifies
//   focus cancel           drop the scheduled switch, keep the current Focus
//   focus toggle "<name>"  hotkeys: on if it isn't, off if it is
//   focus status           debug: what the helper can see
//
// macOS has no public Focus API and its private one rejects unentitled callers, so switching goes
// through a bundled one-step shortcut ("Alfred Focus", built by tools/focus_shortcut.py) that runs
// Shortcuts' own Set Focus action with the name we pass. Reading the Focus list and the active Focus
// needs ~/Library/DoNotDisturb/DB, which macOS only lets apps with Full Disk Access read; without it
// the list comes from the workflow configuration and "what's on" is whatever was last set from here.
import AppKit
import Foundation

let builtInIcons: [(String, String, NSColor)] = [
    ("icon.png", "moon.fill", .systemIndigo),
    ("off.png", "moon.zzz", .systemGray),
    ("hint.png", "lightbulb", .systemYellow),
    ("warning.png", "exclamationmark.triangle.fill", .systemOrange),
    ("install.png", "square.and.arrow.down.fill", .systemIndigo),
    ("timer.png", "timer", .systemIndigo),
]
/// Icons for the standard Focuses when macOS's own list (with its symbols) isn't readable.
let standardFocuses: [(name: String, symbol: String, color: NSColor)] = [
    ("Do Not Disturb", "moon.fill", .systemIndigo), ("Work", "briefcase.fill", .systemTeal),
    ("Personal", "person.fill", .systemPurple), ("Sleep", "bed.double.fill", .systemMint),
    ("Reading", "book.fill", .systemOrange), ("Fitness", "figure.run", .systemGreen),
    ("Gaming", "gamecontroller.fill", .systemBlue), ("Mindfulness", "apple.meditate", .systemCyan),
    ("Driving", "car.fill", .systemBlue),
]
renderBundledIcons(builtInIcons + standardFocuses.map { ("focus-\(slug($0.name)).png", $0.symbol, $0.color) })

func slug(_ s: String) -> String {
    s.lowercased().map { $0.isLetter || $0.isNumber ? String($0) : "-" }.joined()
}

let args = CommandLine.arguments
let mode = args.count > 1 ? args[1] : "list"
let arg = args.count > 2 ? args[2] : ""
let shortcutName = config("shortcut") ?? "Alfred Focus"
let shortcutFile = "Alfred Focus.shortcut"
let defaultDuration = parseDuration((config("default_duration") ?? "30m").split(separator: " ").map(String.init))?.secs ?? 1800
let notifyEnd = config("notify_end") != "0"
/// Overridable so tests can stand in a fake that logs instead of switching Focus.
let shortcutsBin = env["FOCUS_SHORTCUTS_BIN"] ?? "/usr/bin/shortcuts"

// MARK: - State

struct Schedule: Codable { var id: String; var end: Double; var then: String?; var pid: Int32? }
struct State: Codable {
    var active: String?            // last Focus set from Alfred (nil = off)
    var setAt: Double = 0
    var schedule: Schedule?
}
let stateURL = dataDir.appendingPathComponent("state.json")
func loadState() -> State {
    guard let d = try? Data(contentsOf: stateURL), let s = try? JSONDecoder().decode(State.self, from: d) else { return State() }
    return s
}
func saveState(_ s: State) {
    ensureDir(dataDir)
    try? JSONEncoder().encode(s).write(to: stateURL, options: .atomic)
}
/// Every change goes through here: the waiter and Alfred's runs can overlap, and an unlocked
/// read-modify-write lets a waiter put back a schedule that was just replaced.
@discardableResult
func updateState<T>(_ body: (inout State) -> T) -> T {
    ensureDir(dataDir)
    let fd = open(dataDir.appendingPathComponent("state.lock").path, O_CREAT | O_RDWR, 0o644)
    flock(fd, LOCK_EX)
    defer { flock(fd, LOCK_UN); close(fd) }
    var s = loadState()
    let result = body(&s)
    saveState(s)
    return result
}

// MARK: - What macOS knows (needs Full Disk Access)

struct FocusMode { var id: String; var name: String; var symbol: String?; var tint: String? }

let dndDB = URL(fileURLWithPath: NSHomeDirectory() + "/Library/DoNotDisturb/DB")

func readJSON(_ file: String) -> Any? {
    guard let d = try? Data(contentsOf: dndDB.appendingPathComponent(file)) else { return nil }
    return try? JSONSerialization.jsonObject(with: d)
}

/// Every dictionary in a JSON tree. The DB layout is private and has shifted between releases,
/// so look for the keys we need wherever they are instead of following a fixed path.
func dicts(_ v: Any) -> [[String: Any]] {
    if let d = v as? [String: Any] { return [d] + d.values.flatMap(dicts) }
    if let a = v as? [Any] { return a.flatMap(dicts) }
    return []
}

/// The user's Focuses from ModeConfigurations.json, or nil when it can't be read.
func systemModes() -> [FocusMode]? {
    guard let root = readJSON("ModeConfigurations.json") else { return nil }
    var seen = Set<String>(), modes: [FocusMode] = []
    for d in dicts(root) {
        guard let id = d["modeIdentifier"] as? String, let name = d["name"] as? String, !name.isEmpty,
              !seen.contains(id) else { continue }
        if (d["visibility"] as? Int) == 1 { continue }                      // hidden placeholder modes
        seen.insert(id)
        modes.append(FocusMode(id: id, name: name, symbol: d["symbolImageName"] as? String, tint: d["tintColorName"] as? String))
    }
    return modes.isEmpty ? nil : modes
}

/// The mode identifier of the Focus that's on, from Assertions.json: nil = unreadable, "" = none.
/// Only covers Focuses turned on by hand or by Shortcuts, not ones started by a schedule.
func systemActiveModeID() -> String? {
    guard let root = readJSON("Assertions.json") else { return nil }
    var best: (Double, String)? = nil
    for d in dicts(root) {
        guard let details = d["assertionDetails"] as? [String: Any],
              let id = details["assertionDetailsModeIdentifier"] as? String else { continue }
        let start = d["assertionStartDateTimestamp"] as? Double ?? 0
        if best == nil || start > best!.0 { best = (start, id) }
    }
    return best?.1 ?? ""
}

func configuredNames() -> [String] {
    let raw = config("focus_names") ?? standardFocuses.prefix(5).map(\.name).joined(separator: ", ")
    return raw.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
}

let fromSystem = systemModes()
let modes: [FocusMode] = fromSystem ?? configuredNames().map { FocusMode(id: $0, name: $0, symbol: nil, tint: nil) }

/// Name of the Focus that's on. `known` is false when it's only what this workflow last set.
func currentFocus(_ state: State) -> (name: String?, known: Bool) {
    if let id = systemActiveModeID(), fromSystem != nil {
        return (id.isEmpty ? nil : modes.first { $0.id == id }?.name ?? state.active, true)
    }
    return (state.active, false)
}

// MARK: - Icons

func iconFor(_ name: String) -> [String: String] {
    if let m = modes.first(where: { $0.name == name }), let symbol = m.symbol {
        let file = cacheDir.appendingPathComponent("icons/\(symbol)-\(m.tint ?? "none").png")
        if !FileManager.default.fileExists(atPath: file.path) {
            var color = NSColor.systemIndigo
            if let t = m.tint, NSColor.responds(to: NSSelectorFromString(t)),
               let c = NSColor.perform(NSSelectorFromString(t))?.takeUnretainedValue() as? NSColor { color = c }
            renderIcon(symbol: symbol, color: color, to: file)
        }
        if FileManager.default.fileExists(atPath: file.path) { return icon(file.path) }
    }
    if let s = standardFocuses.first(where: { $0.name.lowercased() == name.lowercased() }) { return icon("focus-\(slug(s.name)).png") }
    return icon("icon.png")
}

// MARK: - Shortcuts bridge

func shortcutInstalled() -> Bool {
    let p = Process(), pipe = Pipe()
    p.executableURL = URL(fileURLWithPath: shortcutsBin)
    p.arguments = ["list"]
    p.standardOutput = pipe; p.standardError = FileHandle.nullDevice
    guard (try? p.run()) != nil else { return false }
    let out = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    p.waitUntilExit()
    return out.split(separator: "\n").contains { $0 == shortcutName }
}

/// Runs the bridge shortcut with a Focus name, or "off". Returns an error message on failure.
@discardableResult
func setFocus(_ name: String?) -> String? {
    let input = FileManager.default.temporaryDirectory.appendingPathComponent("alfred-focus-\(UUID().uuidString).txt")
    try? (name ?? "off").write(to: input, atomically: true, encoding: .utf8)
    defer { try? FileManager.default.removeItem(at: input) }
    let p = Process(), err = Pipe()
    p.executableURL = URL(fileURLWithPath: shortcutsBin)
    p.arguments = ["run", shortcutName, "--input-path", input.path]
    p.standardOutput = FileHandle.nullDevice; p.standardError = err
    do { try p.run() } catch { return "Couldn't start Shortcuts" }
    let deadline = Date().addingTimeInterval(30)                          // never hang on a Shortcuts prompt
    while p.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.1) }
    if p.isRunning { p.terminate(); return "Shortcuts didn't answer. Run “\(shortcutName)” once in the Shortcuts app to allow it." }
    if p.terminationStatus != 0 {
        let msg = String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return msg.isEmpty ? "“\(shortcutName)” failed" : msg
    }
    updateState { $0.active = name; $0.setAt = Date().timeIntervalSince1970 }
    return nil
}

func label(_ name: String?) -> String { name ?? "off" }

func pidAlive(_ pid: Int32?) -> Bool { pid.map { kill($0, 0) == 0 } ?? false }

// MARK: - Query parsing

let offWords: Set = ["off", "none", "stop", "end", "disable"]
let aliases = ["dnd": "Do Not Disturb", "donotdisturb": "Do Not Disturb", "quiet": "Do Not Disturb", "silent": "Do Not Disturb"]

struct Request {
    var focusWords: String                 // what the user typed for the Focus ("" = default)
    var secs: Double?
    var thenWords: String?                 // after "then"
}

/// "<focus> [<duration> | for <duration> | until <time>] [then <focus>|off]"
func parseRequest(_ q: String) -> Request {
    var main = q, thenWords: String? = nil
    if let r = q.range(of: #"\s+(then|->|→|>)\s*"#, options: [.regularExpression, .caseInsensitive]) {
        main = String(q[..<r.lowerBound]); thenWords = String(q[r.upperBound...]).trimmingCharacters(in: .whitespaces)
    }
    let words = main.split(separator: " ").map(String.init)
    for i in 0..<words.count {
        let w = words[i].lowercased()
        if ["until", "till", "til", "at"].contains(w), i + 2 == words.count,
           let t = parseClockTime(words[i + 1]) {
            return Request(focusWords: words[..<i].joined(separator: " "), secs: t.timeIntervalSinceNow, thenWords: thenWords)
        }
        let rest = Array(words[(w == "for" ? i + 1 : i)...])
        if !rest.isEmpty, let (secs, used) = parseDuration(rest), used == rest.count {
            return Request(focusWords: words[..<i].joined(separator: " "), secs: secs, thenWords: thenWords)
        }
    }
    return Request(focusWords: main.trimmingCharacters(in: .whitespaces), secs: nil, thenWords: thenWords)
}

/// Focuses matching what was typed, best first. Exact, prefix, word prefix, initials ("dnd"), alias.
func matches(_ typed: String) -> [String] {
    let t = typed.lowercased().trimmingCharacters(in: .whitespaces)
    let names = modes.map(\.name)
    if t.isEmpty { return names }
    let compact = t.replacingOccurrences(of: " ", with: "")
    func score(_ n: String) -> Int? {
        let l = n.lowercased()
        if l == t { return 0 }
        if l.hasPrefix(t) { return 1 }
        if l.split(separator: " ").contains(where: { $0.hasPrefix(t) }) { return 2 }
        if String(l.split(separator: " ").compactMap(\.first)) == compact { return 3 }
        if let a = aliases[compact], a.lowercased() == l { return 3 }
        if l.contains(t) { return 4 }
        return nil
    }
    return names.compactMap { n in score(n).map { (n, $0) } }.sorted { $0.1 < $1.1 }.map(\.0)
}

/// A single Focus for "then …": nil target means off. Unknown names pass through for Shortcuts to resolve.
func resolveThen(_ words: String) -> (name: String?, ok: Bool) {
    if offWords.contains(words.lowercased()) || words.isEmpty { return (nil, true) }
    if let m = matches(words).first { return (m, true) }
    return (words, false)
}

func payload(_ focus: String?, secs: Double? = nil, then: String? = nil) -> String {
    var o: [String: Any] = ["focus": focus ?? NSNull()]
    if let secs = secs { o["secs"] = secs; o["then"] = then ?? NSNull() }
    return String(data: try! JSONSerialization.data(withJSONObject: o), encoding: .utf8)!
}

// MARK: - Commands

func startSchedule(after secs: Double, then: String?) {
    let id = UUID().uuidString
    updateState { $0.schedule = Schedule(id: id, end: Date().timeIntervalSince1970 + secs, then: then) }
    spawnDetached(["wait", id])
}

/// Makes the scheduled switch. Called by the waiter, or by `list` when the waiter died (reboot, logout).
func finishSchedule(_ sched: Schedule) {
    // Claim it first, so a replaced or already-finished plan never switches.
    let before: String?? = updateState { s in
        guard s.schedule?.id == sched.id else { return nil }
        s.schedule = nil
        return .some(s.active)
    }
    guard let before = before else { return }
    let error = setFocus(sched.then)
    guard notifyEnd || error != nil else { return }
    let text = error.map { "Couldn't switch Focus: \($0)" }
        ?? (sched.then.map { "\(label(before)) ended · \($0) is on" } ?? "\(before ?? "Focus") ended · Focus is off")
    runAlfredTrigger("ended", argument: text)
}

switch mode {
case "run":
    guard let d = arg.data(using: .utf8), let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { exit(1) }
    if o["action"] as? String == "install" {
        NSWorkspace.shared.open(URL(fileURLWithPath: shortcutFile)); exit(0)
    }
    if o["action"] as? String == "cancel" {
        updateState { $0.schedule = nil }
        print("Scheduled switch cancelled", terminator: ""); exit(0)
    }
    let focus = o["focus"] as? String
    updateState { $0.schedule = nil }                                      // a new choice replaces any plan
    if let error = setFocus(focus) { print("Couldn't set Focus: \(error)", terminator: ""); exit(0) }
    if let secs = o["secs"] as? Double { startSchedule(after: secs, then: o["then"] as? String) }

case "wait":
    let mine = updateState { s -> Bool in
        guard s.schedule?.id == arg else { return false }
        s.schedule?.pid = getpid(); return true
    }
    guard mine else { exit(0) }
    while true {
        guard let sched = loadState().schedule, sched.id == arg else { exit(0) }   // replaced or cancelled
        let left = sched.end - Date().timeIntervalSince1970
        if left <= 0 { finishSchedule(sched); break }
        Thread.sleep(forTimeInterval: min(left, 5))                                 // wall clock: survives sleep
    }

case "toggle":
    let name = matches(arg).first ?? arg
    let on = currentFocus(loadState()).name == name
    updateState { $0.schedule = nil }
    if let error = setFocus(on ? nil : name) { print("Couldn't set Focus: \(error)", terminator: "") }

case "status":
    let s = loadState()
    print("shortcut “\(shortcutName)” installed:", shortcutInstalled())
    print("Focus list from:", fromSystem != nil ? "macOS (Full Disk Access)" : "workflow configuration")
    print("modes:", modes.map { "\($0.name) [\($0.id)]" }.joined(separator: ", "))
    print("active:", currentFocus(s))
    print("schedule:", s.schedule.map { "\(label($0.then)) at \(Date(timeIntervalSince1970: $0.end)), waiter alive: \(pidAlive($0.pid))" } ?? "none")

default: // list
    guard shortcutInstalled() else {
        output([
            Item(title: "Install the “\(shortcutName)” shortcut", subtitle: "One-time setup: Alfred switches Focus through it · ↩ open in Shortcuts",
                 arg: "{\"action\":\"install\"}", icon: icon("install.png")),
            message("Then run this again", "Click “Add Shortcut”, then type focus again", icon: "hint.png"),
        ])
        exit(0)
    }
    var state = loadState()
    let now = Date().timeIntervalSince1970
    // A schedule whose waiter died (restart, logout): catch up if it's overdue, otherwise restart the waiter.
    if let sched = state.schedule, !pidAlive(sched.pid) {
        if sched.end <= now { finishSchedule(sched); state = loadState() }
        else { spawnDetached(["wait", sched.id]) }
    }
    let (active, known) = currentFocus(state)
    let q = arg.trimmingCharacters(in: .whitespaces)
    var items: [Item] = []

    // What's on now
    if let sched = state.schedule {
        let left = sched.end - now
        items.append(Item(uid: "status", title: "\(label(active)) · \(clockDuration(left)) left, then \(label(sched.then))",
                          subtitle: "Switches at \(shortTime.string(from: Date(timeIntervalSince1970: sched.end))) · ↩ cancel the switch and stay in \(label(active))",
                          arg: "{\"action\":\"cancel\"}", icon: icon("timer.png")))
    } else if q.isEmpty, let a = active {
        items.append(message("\(a) is on", known ? "Pick another Focus to switch, or turn it off" : "Last set from Alfred · changes made elsewhere don't show here",
                             icon: iconFor(a)["path"]!))
    }

    let req = parseRequest(q)
    let lowered = req.focusWords.lowercased()
    if offWords.contains(lowered) {
        items.append(Item(uid: "off", title: "Turn Focus off", subtitle: active.map { "Ends \($0)" } ?? "", arg: payload(nil), icon: icon("off.png")))
        output(items, rerun: state.schedule == nil ? nil : 1, skipKnowledge: true); exit(0)
    }

    var then: (name: String?, ok: Bool) = (nil, true)
    if let tw = req.thenWords { then = resolveThen(tw) }
    let timed = req.secs != nil || req.thenWords != nil
    let secs = req.secs ?? defaultDuration
    var candidates = matches(req.focusWords)
    if req.focusWords.isEmpty && timed {                                        // "focus 20m" = Do Not Disturb
        candidates = [modes.first { $0.id == "com.apple.donotdisturb.mode.default" }?.name
                      ?? matches("Do Not Disturb").first ?? "Do Not Disturb"]
    }
    let literal = candidates.isEmpty && !req.focusWords.isEmpty
    if literal { candidates = [req.focusWords] }                               // let Shortcuts look the name up

    let endText = shortTime.string(from: Date().addingTimeInterval(secs))
    for name in candidates {
        let isOn = name == active && state.schedule == nil
        if timed {
            items.append(Item(uid: "timed-\(name)", title: "\(name) for \(humanDuration(secs)), then \(label(then.name))",
                              subtitle: "Until \(endText)" + (then.ok ? "" : " · “\(then.name!)” isn't in your Focus list") + (literal ? " · Shortcuts will look up “\(name)”" : ""),
                              arg: payload(name, secs: secs, then: then.name), icon: iconFor(name)))
        } else {
            items.append(Item(uid: "focus-\(name)", title: name,
                              subtitle: (isOn ? "On now · ↩ keep it on" : "↩ turn on") + " · ⌘↩ for \(humanDuration(defaultDuration)) · add a time: “\(name.lowercased()) 20m”"
                                  + (literal ? " · not in your Focus list" : ""),
                              arg: payload(name), icon: iconFor(name), autocomplete: name + " ",
                              mods: ["cmd": Mod(subtitle: "\(name) for \(humanDuration(defaultDuration)), until \(shortTime.string(from: Date().addingTimeInterval(defaultDuration))), then off",
                                                arg: payload(name, secs: defaultDuration, then: nil))]))
        }
    }
    if q.isEmpty && (active != nil || !known) {
        items.append(Item(uid: "off", title: "Turn Focus off", subtitle: active.map { "Ends \($0)" } ?? "", arg: payload(nil), icon: icon("off.png")))
    }
    if q.isEmpty && fromSystem == nil {
        items.append(message("Showing the Focus names from Configure Workflow",
                             "Give Alfred Full Disk Access to list your own Focuses and see which one is on", icon: "hint.png"))
    }
    output(items, rerun: state.schedule == nil ? nil : 1, skipKnowledge: true)
}
