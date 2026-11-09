// Native helper for the Color Filters Alfred workflow.
// Controls Night Shift (CoreBrightness) and Accessibility Color Filters (MediaAccessibility).
// Both are private macOS APIs, resolved at runtime so a missing symbol fails gracefully.
import AppKit
import Foundation

// MARK: - Private API bindings

func sym<T>(_ name: String, _: T.Type) -> T? {
    guard let p = dlsym(UnsafeMutableRawPointer(bitPattern: -2), name) else { return nil }
    return unsafeBitCast(p, to: T.self)
}

enum ColorFilter {
    static let category: Int32 = 1          // "__Color__" category (not invert)
    static let applyMagic: Int32 = 8        // asks universalaccessd to re-read the prefs
    static let loaded: Bool = {
        dlopen("/System/Library/Frameworks/MediaAccessibility.framework/MediaAccessibility", RTLD_NOW)
        dlopen("/System/Library/PrivateFrameworks/UniversalAccess.framework/UniversalAccess", RTLD_NOW)
        return true
    }()
    static let getEnabled = sym("MADisplayFilterPrefGetCategoryEnabled", (@convention(c) (Int32) -> Bool).self)
    static let setEnabled = sym("MADisplayFilterPrefSetCategoryEnabled", (@convention(c) (Int32, Bool) -> Void).self)
    static let getType = sym("MADisplayFilterPrefGetType", (@convention(c) (Int32) -> Int32).self)
    static let setType = sym("MADisplayFilterPrefSetType", (@convention(c) (Int32, Int32) -> Void).self)
    static let getHue = sym("MADisplayFilterPrefGetSingleColorHue", (@convention(c) () -> Double).self)
    static let setHue = sym("MADisplayFilterPrefSetSingleColorHue", (@convention(c) (Double) -> Void).self)
    static let getIntensity = sym("MADisplayFilterPrefGetSingleColorIntensity", (@convention(c) () -> Double).self)
    static let setIntensity = sym("MADisplayFilterPrefSetSingleColorIntensity", (@convention(c) (Double) -> Void).self)
    static let start = sym("_UniversalAccessDStart", (@convention(c) (Int32) -> Void).self)

    static var available: Bool { _ = loaded; return getEnabled != nil && setEnabled != nil && setType != nil && start != nil }
    static var enabled: Bool { _ = loaded; return getEnabled?(category) ?? false }
    static var type: Int32 { _ = loaded; return getType?(category) ?? 0 }
    static var hue: Double { _ = loaded; return getHue?() ?? 0 }
    static var intensity: Double { _ = loaded; return getIntensity?() ?? 1 }

    static func apply(_ f: Filter) {
        _ = loaded
        setType?(category, f.kind.rawValue)
        if f.kind == .tint {
            setHue?(f.hue / 360)
            setIntensity?(f.intensity / 100)
        }
        setEnabled?(category, true)
        start?(applyMagic)
    }

    static func turnOff() {
        _ = loaded
        setEnabled?(category, false)
        start?(applyMagic)
    }
}

enum NightShift {
    struct Status { var active = false; var enabled = false }
    static let client: NSObject? = {
        dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_NOW)
        guard let cls = NSClassFromString("CBBlueLightClient") as? NSObject.Type else { return nil }
        return cls.init()
    }()
    static var available: Bool { client != nil }

    static func call<T>(_ name: String, _: T.Type) -> T? {
        guard let c = client, c.responds(to: Selector(name)) else { return nil }
        return unsafeBitCast(c.method(for: Selector(name)), to: T.self)
    }

    static var status: Status {
        typealias Fn = @convention(c) (AnyObject, Selector, UnsafeMutableRawPointer) -> Bool
        guard let c = client, let f = call("getBlueLightStatus:", Fn.self) else { return Status() }
        // struct { BOOL active; BOOL enabled; BOOL sunSchedulePermitted; int mode; ... }
        let buf = UnsafeMutableRawPointer.allocate(byteCount: 128, alignment: 8)
        defer { buf.deallocate() }
        buf.initializeMemory(as: UInt8.self, repeating: 0, count: 128)
        _ = f(c, Selector(("getBlueLightStatus:")), buf)
        return Status(active: buf.load(as: UInt8.self) != 0, enabled: buf.load(fromByteOffset: 1, as: UInt8.self) != 0)
    }

    static var strength: Float {
        typealias Fn = @convention(c) (AnyObject, Selector, UnsafeMutablePointer<Float>) -> Bool
        var v: Float = 0
        if let c = client, let f = call("getStrength:", Fn.self) { _ = f(c, Selector(("getStrength:")), &v) }
        return v
    }

    static func setEnabled(_ on: Bool) {
        typealias Fn = @convention(c) (AnyObject, Selector, Bool) -> Bool
        if let c = client, let f = call("setEnabled:", Fn.self) { _ = f(c, Selector(("setEnabled:")), on) }
    }

    static func setStrength(_ v: Float) {
        typealias Fn = @convention(c) (AnyObject, Selector, Float, Bool) -> Bool
        if let c = client, let f = call("setStrength:commit:", Fn.self) { _ = f(c, Selector(("setStrength:commit:")), v, true) }
    }
}

// MARK: - Filters (user-editable)

enum Kind: Int32, Codable, CaseIterable {
    case grayscale = 1, protanopia = 2, deuteranopia = 4, tritanopia = 8, tint = 16
    var key: String { ["grayscale", "red-green", "green-red", "blue-yellow", "tint"][Kind.allCases.firstIndex(of: self)!] }
    init?(key: String) { guard let k = Kind.allCases.first(where: { $0.key == key }) else { return nil }; self = k }
}

struct Filter {
    var id: String, name: String, kind: Kind, hue: Double, intensity: Double

    func matchesCurrent() -> Bool {
        guard ColorFilter.type == kind.rawValue else { return false }
        guard kind == .tint else { return true }
        return abs(ColorFilter.hue * 360 - hue) < 1 && abs(ColorFilter.intensity * 100 - intensity) < 1
    }
}

let defaultFiltersJSON = """
{
  "_help": "Edit, add or remove filters. type: tint | grayscale | red-green | green-red | blue-yellow. For tint: hue 0-360 (0 red, 30 amber, 120 green, 240 blue), intensity 0-100.",
  "filters": [
    { "name": "Red",       "type": "tint", "hue": 14, "intensity": 100 },
    { "name": "Amber",     "type": "tint", "hue": 32, "intensity": 70 },
    { "name": "Grayscale", "type": "grayscale" }
  ]
}

"""

let filtersFile = dataDir.appendingPathComponent("filters.json")

func slug(_ s: String) -> String { s.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: "-") }

func ensureFiltersFile() {
    guard !FileManager.default.fileExists(atPath: filtersFile.path) else { return }
    try? FileManager.default.createDirectory(at: dataDir, withIntermediateDirectories: true)
    try? defaultFiltersJSON.write(to: filtersFile, atomically: true, encoding: .utf8)
}

/// Returns filters, or an error message if the file can't be parsed.
func loadFilters() -> ([Filter], String?) {
    ensureFiltersFile()
    let data = (try? Data(contentsOf: filtersFile)) ?? Data(defaultFiltersJSON.utf8)
    guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let list = root["filters"] as? [[String: Any]] else {
        return ([], "filters.json isn't valid JSON")
    }
    var out: [Filter] = [], problems: [String] = []
    for item in list {
        let name = (item["name"] as? String) ?? "Filter"
        guard let kind = Kind(key: (item["type"] as? String) ?? "tint") else { problems.append(name); continue }
        let hue = (item["hue"] as? NSNumber)?.doubleValue ?? 0
        let intensity = (item["intensity"] as? NSNumber)?.doubleValue ?? 100
        out.append(Filter(id: slug(name), name: name, kind: kind,
                          hue: min(max(hue, 0), 360), intensity: min(max(intensity, 0), 100)))
    }
    return (out, problems.isEmpty ? nil : "Unknown type in: " + problems.joined(separator: ", "))
}

// MARK: - Icons


func filterColor(_ f: Filter) -> NSColor {
    switch f.kind {
    case .tint: return NSColor(hue: f.hue / 360, saturation: 0.85, brightness: 0.95, alpha: 1)
    case .grayscale: return .systemGray
    case .protanopia: return .systemRed
    case .deuteranopia: return .systemGreen
    case .tritanopia: return .systemBlue
    }
}

/// Icon for a filter, rendered once into the cache and reused.
func filterIcon(_ f: Filter, on: Bool) -> String {
    let name = "\(f.kind.key)-\(Int(f.hue))-\(on ? "on" : "off").png"
    let url = cacheDir.appendingPathComponent("icons/" + name)
    if !FileManager.default.fileExists(atPath: url.path) {
        let symbol = f.kind == .tint ? (on ? "circle.fill" : "circle") : (on ? "circle.lefthalf.filled" : "circle.lefthalf.striped.horizontal")
        renderIcon(symbol: symbol, color: filterColor(f), to: url)
    }
    return url.path
}

/// Fixed icons bundled with the workflow (rendered at build time).
let bundledIcons: [(String, String, NSColor)] = [
    ("icon.png", "circle.lefthalf.filled", .systemOrange),
    ("nightshift-on.png", "moon.fill", .systemOrange),
    ("nightshift-off.png", "moon", .systemGray),
    ("off.png", "sun.max", .systemGray),
    ("edit.png", "slider.horizontal.3", .systemGray),
    ("warning.png", "exclamationmark.triangle", .systemYellow),
]

// MARK: - Alfred output



func pct(_ v: Float) -> Int { Int((v * 100).rounded()) }

func listItems(query: String) -> [Item] {
    let q = query.trimmingCharacters(in: .whitespaces).lowercased()
    let number = Int(q.filter(\.isNumber)).map { min(max($0, 0), 100) }
    var items: [Item] = []

    // Night Shift
    if NightShift.available {
        let on = NightShift.status.enabled, strength = pct(NightShift.strength)
        let icon = ["path": on ? "nightshift-on.png" : "nightshift-off.png"]
        if let n = number, q.allSatisfy({ $0.isNumber || $0 == "%" || $0 == " " }) || q.hasPrefix("n") {
            items.append(Item(uid: "nightshift-set", title: "Night Shift at \(n)%",
                              subtitle: "Turns Night Shift on with \(n)% warmth (now \(on ? "on, \(strength)%" : "off"))",
                              arg: "nightshift:\(n)", icon: icon))
        }
        items.append(Item(uid: "nightshift", title: "Night Shift",
                          subtitle: on ? "On · \(strength)% warmth · Return to turn off" : "Off · Return to turn on at \(strength)% · type a number for warmth",
                          arg: "nightshift:toggle", icon: icon, match: "night shift ns warm"))
    } else {
        items.append(Item(title: "Night Shift unavailable", subtitle: "This Mac doesn't expose Night Shift", arg: nil, valid: false, icon: ["path": "warning.png"]))
    }

    // Color filters
    let (filters, problem) = loadFilters()
    if ColorFilter.available {
        let active = ColorFilter.enabled
        for f in filters {
            let on = active && f.matchesCurrent()
            let detail = f.kind == .tint ? "Tint \(Int(f.hue))° · \(Int(f.intensity))%" : f.kind.key.capitalized
            items.append(Item(uid: "filter-" + f.id, title: f.name + " filter",
                              subtitle: on ? "On · \(detail) · Return to turn off" : "\(detail) · Return to turn on",
                              arg: on ? "filter-off" : "filter:" + f.id,
                              icon: ["path": filterIcon(f, on: on)], match: "\(f.name) filter color \(f.kind.key)"))
        }
        if active && !filters.contains(where: { $0.matchesCurrent() }) {
            items.append(Item(uid: "filter-other", title: "Color filter (custom)", subtitle: "On · set in System Settings · Return to turn off",
                              arg: "filter-off", icon: ["path": "off.png"], match: "filter color custom off"))
        }
    } else {
        items.append(Item(title: "Color Filters unavailable", subtitle: "This macOS version doesn't expose Color Filters", arg: nil, valid: false, icon: ["path": "warning.png"]))
    }
    if let problem {
        items.append(Item(title: "Couldn't read some filters", subtitle: problem + " · Return to edit", arg: "edit", icon: ["path": "warning.png"]))
    }

    if (NightShift.available && NightShift.status.enabled) || (ColorFilter.available && ColorFilter.enabled) {
        items.append(Item(uid: "all-off", title: "Turn everything off", subtitle: "Night Shift and color filter",
                          arg: "all-off", icon: ["path": "off.png"], match: "off all everything clear none"))
    }
    items.append(Item(uid: "edit", title: "Edit filters…", subtitle: "Add your own tints or other filters in filters.json",
                      arg: "edit", icon: ["path": "edit.png"], match: "edit filters settings presets add"))

    // Filter by query words (numbers only drive the Night Shift strength item).
    let words = q.split(separator: " ").map(String.init).filter { !$0.allSatisfy { $0.isNumber || $0 == "%" } }
    guard !words.isEmpty else { return items }
    return items.filter { item in
        let hay = (item.title + " " + (item.match ?? "")).lowercased()
        let tokens = hay.split(whereSeparator: { !$0.isLetter && !$0.isNumber })
        return words.allSatisfy { w in tokens.contains { $0.hasPrefix(w) } } || item.uid == "nightshift-set"
    }
}

func run(_ arg: String) {
    switch arg {
    case "nightshift:toggle":
        NightShift.setEnabled(!NightShift.status.enabled)
    case let a where a.hasPrefix("nightshift:"):
        let n = Float(a.dropFirst("nightshift:".count)) ?? 50
        if n <= 0 { NightShift.setEnabled(false) } else { NightShift.setStrength(n / 100); NightShift.setEnabled(true) }
    case let a where a.hasPrefix("filter:"):
        let id = String(a.dropFirst("filter:".count))
        let (filters, _) = loadFilters()
        guard let f = filters.first(where: { $0.id == id || slug($0.name) == slug(id) }) else {
            FileHandle.standardError.write("No filter named \(id)\n".data(using: .utf8)!); exit(1)
        }
        // Calling a filter that's already on turns it off, so one hotkey can toggle it.
        if ColorFilter.enabled && f.matchesCurrent() { ColorFilter.turnOff() } else { ColorFilter.apply(f) }
    case "filter-off":
        ColorFilter.turnOff()
    case "all-off":
        if NightShift.status.enabled { NightShift.setEnabled(false) }
        if ColorFilter.enabled { ColorFilter.turnOff() }
    case "edit":
        ensureFiltersFile()
        NSWorkspace.shared.open(filtersFile)
    default:
        FileHandle.standardError.write("Unknown action \(arg)\n".data(using: .utf8)!); exit(1)
    }
}

// MARK: - Entry

let args = CommandLine.arguments.dropFirst()
switch args.first {
case "list": output(listItems(query: args.dropFirst().joined(separator: " ")))
case "run": run(args.dropFirst().joined(separator: " "))
case "status":
    let s = NightShift.status
    print("nightshift available=\(NightShift.available) enabled=\(s.enabled) active=\(s.active) strength=\(pct(NightShift.strength))")
    print("filter available=\(ColorFilter.available) enabled=\(ColorFilter.enabled) type=\(ColorFilter.type) hue=\(ColorFilter.hue * 360) intensity=\(ColorFilter.intensity * 100)")
case "render-icons":
    let dir = URL(fileURLWithPath: args.dropFirst().first ?? ".")
    for (file, symbol, color) in bundledIcons { renderIcon(symbol: symbol, color: color, to: dir.appendingPathComponent(file), size: file == "icon.png" ? 256 : 128) }
default:
    print("usage: color-filters list [query] | run <action> | status | render-icons <dir>")
    print("actions: nightshift:toggle | nightshift:<0-100> | filter:<name> | filter-off | all-off | edit")
}
