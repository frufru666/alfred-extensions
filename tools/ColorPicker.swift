// Color picker and converter for Alfred.
//   color list "<query>"   Script Filter: pick action + history, or formats for a typed color
//   color pick             system screen sampler (loupe); saves to history and prints #RRGGBB
import AppKit
import Foundation

renderBundledIcons([
    ("icon.png", "eyedropper", .systemPink),
    ("pick.png", "eyedropper.halffull", .systemPink),
    ("hint.png", "lightbulb", .systemYellow),
    ("warning.png", "exclamationmark.triangle", .systemYellow),
])

let args = CommandLine.arguments
let mode = args.count > 1 ? args[1] : "list"
let query = (args.count > 2 ? args[2] : "").trimmingCharacters(in: .whitespaces)
let historyFile = dataDir.appendingPathComponent("history.json")

struct RGB: Equatable { var r, g, b: Double; var a: Double = 1 }   // sRGB, 0…1

// MARK: - History

func loadHistory() -> [String] { (try? JSONDecoder().decode([String].self, from: Data(contentsOf: historyFile))) ?? [] }
func remember(_ hex: String) {
    var h = loadHistory().filter { $0 != hex }
    h.insert(hex, at: 0)
    ensureDir(dataDir)
    try? JSONEncoder().encode(Array(h.prefix(30))).write(to: historyFile, options: .atomic)
}

// MARK: - Conversions

func hex(_ c: RGB) -> String {
    let s = String(format: "#%02X%02X%02X", Int((c.r * 255).rounded()), Int((c.g * 255).rounded()), Int((c.b * 255).rounded()))
    return c.a < 1 ? s + String(format: "%02X", Int((c.a * 255).rounded())) : s
}

func hsl(_ c: RGB) -> (h: Double, s: Double, l: Double) {
    let mx = max(c.r, c.g, c.b), mn = min(c.r, c.g, c.b), l = (mx + mn) / 2
    guard mx != mn else { return (0, 0, l * 100) }
    let d = mx - mn
    let s = l > 0.5 ? d / (2 - mx - mn) : d / (mx + mn)
    var h: Double
    switch mx {
    case c.r: h = (c.g - c.b) / d + (c.g < c.b ? 6 : 0)
    case c.g: h = (c.b - c.r) / d + 2
    default: h = (c.r - c.g) / d + 4
    }
    h *= 60
    return (h, s * 100, l * 100)
}

func oklch(_ c: RGB) -> (l: Double, c: Double, h: Double) {
    func lin(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
    let r = lin(c.r), g = lin(c.g), b = lin(c.b)
    let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
    let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
    let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
    let L = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s
    let A = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s
    let B = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
    var h = atan2(B, A) * 180 / .pi
    if h < 0 { h += 360 }
    return (L, sqrt(A * A + B * B), h)
}

func fromHSL(_ h: Double, _ s: Double, _ l: Double) -> RGB {
    let s = s / 100, l = l / 100
    let k = { (n: Double) in (n + h / 30).truncatingRemainder(dividingBy: 12) }
    let a = s * min(l, 1 - l)
    let f = { (n: Double) in l - a * max(-1, min(k(n) - 3, 9 - k(n), 1)) }
    return RGB(r: f(0), g: f(8), b: f(4))
}

let cssNames: [String: String] = {
    let raw = "aliceblue f0f8ff antiquewhite faebd7 aqua 00ffff aquamarine 7fffd4 azure f0ffff beige f5f5dc bisque ffe4c4 black 000000 blanchedalmond ffebcd blue 0000ff blueviolet 8a2be2 brown a52a2a burlywood deb887 cadetblue 5f9ea0 chartreuse 7fff00 chocolate d2691e coral ff7f50 cornflowerblue 6495ed cornsilk fff8dc crimson dc143c cyan 00ffff darkblue 00008b darkcyan 008b8b darkgoldenrod b8860b darkgray a9a9a9 darkgreen 006400 darkgrey a9a9a9 darkkhaki bdb76b darkmagenta 8b008b darkolivegreen 556b2f darkorange ff8c00 darkorchid 9932cc darkred 8b0000 darksalmon e9967a darkseagreen 8fbc8f darkslateblue 483d8b darkslategray 2f4f4f darkturquoise 00ced1 darkviolet 9400d3 deeppink ff1493 deepskyblue 00bfff dimgray 696969 dodgerblue 1e90ff firebrick b22222 floralwhite fffaf0 forestgreen 228b22 fuchsia ff00ff gainsboro dcdcdc ghostwhite f8f8ff gold ffd700 goldenrod daa520 gray 808080 green 008000 greenyellow adff2f grey 808080 honeydew f0fff0 hotpink ff69b4 indianred cd5c5c indigo 4b0082 ivory fffff0 khaki f0e68c lavender e6e6fa lavenderblush fff0f5 lawngreen 7cfc00 lemonchiffon fffacd lightblue add8e6 lightcoral f08080 lightcyan e0ffff lightgoldenrodyellow fafad2 lightgray d3d3d3 lightgreen 90ee90 lightgrey d3d3d3 lightpink ffb6c1 lightsalmon ffa07a lightseagreen 20b2aa lightskyblue 87cefa lightslategray 778899 lightsteelblue b0c4de lightyellow ffffe0 lime 00ff00 limegreen 32cd32 linen faf0e6 magenta ff00ff maroon 800000 mediumaquamarine 66cdaa mediumblue 0000cd mediumorchid ba55d3 mediumpurple 9370db mediumseagreen 3cb371 mediumslateblue 7b68ee mediumspringgreen 00fa9a mediumturquoise 48d1cc mediumvioletred c71585 midnightblue 191970 mintcream f5fffa mistyrose ffe4e1 moccasin ffe4b5 navajowhite ffdead navy 000080 oldlace fdf5e6 olive 808000 olivedrab 6b8e23 orange ffa500 orangered ff4500 orchid da70d6 palegoldenrod eee8aa palegreen 98fb98 paleturquoise afeeee palevioletred db7093 papayawhip ffefd5 peachpuff ffdab9 peru cd853f pink ffc0cb plum dda0dd powderblue b0e0e6 purple 800080 rebeccapurple 663399 red ff0000 rosybrown bc8f8f royalblue 4169e1 saddlebrown 8b4513 salmon fa8072 sandybrown f4a460 seagreen 2e8b57 seashell fff5ee sienna a0522d silver c0c0c0 skyblue 87ceeb slateblue 6a5acd slategray 708090 snow fffafa springgreen 00ff7f steelblue 4682b4 tan d2b48c teal 008080 thistle d8bfd8 tomato ff6347 turquoise 40e0d0 violet ee82ee wheat f5deb3 white ffffff whitesmoke f5f5f5 yellow ffff00 yellowgreen 9acd32"
    let p = raw.split(separator: " ").map(String.init)
    return Dictionary(stride(from: 0, to: p.count, by: 2).map { (p[$0], p[$0 + 1]) }, uniquingKeysWith: { a, _ in a })
}()

func parseHex(_ s: String) -> RGB? {
    var h = s.hasPrefix("#") ? String(s.dropFirst()) : s
    guard [3, 4, 6, 8].contains(h.count), h.allSatisfy(\.isHexDigit) else { return nil }
    if h.count <= 4 { h = h.map { "\($0)\($0)" }.joined() }
    let v = UInt64(h, radix: 16)!
    if h.count == 8 { return RGB(r: Double(v >> 24 & 255) / 255, g: Double(v >> 16 & 255) / 255, b: Double(v >> 8 & 255) / 255, a: Double(v & 255) / 255) }
    return RGB(r: Double(v >> 16 & 255) / 255, g: Double(v >> 8 & 255) / 255, b: Double(v & 255) / 255)
}

func parseColor(_ raw: String) -> RGB? {
    let s = raw.lowercased().replacingOccurrences(of: " ", with: "")
    if let c = parseHex(s) { return c }
    if let n = cssNames[s] { return parseHex(n) }
    // Read numbers from the spaced original: "hsl(32 100% 50%)" must not become "32100%50%".
    let nums = raw.lowercased().replacingOccurrences(of: #"[^0-9.,%/]"#, with: ",", options: .regularExpression)
        .split(whereSeparator: { $0 == "," || $0 == "/" }).map(String.init).filter { !$0.isEmpty }
    let vals = nums.compactMap { Double($0.replacingOccurrences(of: "%", with: "")) }
    guard vals.count >= 3 else { return nil }
    if s.hasPrefix("hsl") { return fromHSL(vals[0], vals[1], vals[2]) }
    // rgb(…) or bare "255 136 0" / "1 0.5 0"
    let scale = vals.prefix(3).allSatisfy { $0 <= 1 } && !s.hasPrefix("rgb") ? 1.0 : 255.0
    return RGB(r: vals[0] / scale, g: vals[1] / scale, b: vals[2] / scale, a: vals.count > 3 ? min(vals[3], 1) : 1)
}

// MARK: - Swatches

func swatch(_ c: RGB) -> String {
    let url = cacheDir.appendingPathComponent("swatches/\(hex(c).dropFirst()).png")
    if !FileManager.default.fileExists(atPath: url.path) {
        let size = 128
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4,
                                   hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        let path = NSBezierPath(ovalIn: NSRect(x: 12, y: 12, width: 104, height: 104))
        NSColor(srgbRed: c.r, green: c.g, blue: c.b, alpha: c.a).setFill()
        path.fill()
        NSColor(white: 0.5, alpha: 0.35).setStroke()   // keeps white/black swatches visible on any theme
        path.lineWidth = 3
        path.stroke()
        NSGraphicsContext.restoreGraphicsState()
        ensureDir(url.deletingLastPathComponent())
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }
    return url.path
}

func f(_ v: Double, _ d: Int = 0) -> String { fmt(v, digits: d, grouping: false) }

func formats(_ c: RGB) -> [(String, String)] {
    let (h, s, l) = hsl(c), ok = oklch(c)
    let r = Int((c.r * 255).rounded()), g = Int((c.g * 255).rounded()), b = Int((c.b * 255).rounded())
    let alpha = c.a < 1 ? " / \(f(c.a, 2))" : ""
    var out = [
        ("HEX", hex(c)),
        ("RGB", "rgb(\(r) \(g) \(b)\(alpha))"),
        ("HSL", "hsl(\(f(h)) \(f(s))% \(f(l))%\(alpha))"),
        ("OKLCH", "oklch(\(f(ok.l * 100, 1))% \(f(ok.c, 3)) \(f(ok.h, 1))\(alpha))"),
        ("SwiftUI", "Color(red: \(f(c.r, 3)), green: \(f(c.g, 3)), blue: \(f(c.b, 3))\(c.a < 1 ? ", opacity: \(f(c.a, 2))" : ""))"),
        ("Lowercase HEX", hex(c).lowercased()),
    ]
    if let name = cssNames.first(where: { parseHex($0.value) == c })?.key { out.insert(("CSS name", name), at: 1) }
    return out
}

// MARK: - Pick

if mode == "pick" {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    app.activate(ignoringOtherApps: true)
    DispatchQueue.main.async {
        NSColorSampler().show { picked in
            if let c = picked?.usingColorSpace(.sRGB) {
                let value = hex(RGB(r: Double(c.redComponent), g: Double(c.greenComponent), b: Double(c.blueComponent)))
                remember(value)
                print(value, terminator: "")
                exit(0)
            }
            exit(1)   // Escape
        }
    }
    app.run()
}

// MARK: - List

var items: [Item] = []
if query.isEmpty {
    items.append(Item(uid: "pick", title: "Pick a color from the screen", subtitle: "Copies the HEX and shows all formats · Esc cancels the loupe",
                      arg: "pick", icon: icon("pick.png"), variables: ["action": "pick"]))
    for h in loadHistory() {
        guard let c = parseHex(h) else { continue }
        let (hh, ss, ll) = hsl(c)
        items.append(Item(uid: "h-\(h)", title: h, subtitle: "rgb(\(Int(c.r * 255)) \(Int(c.g * 255)) \(Int(c.b * 255))) · hsl(\(f(hh)) \(f(ss))% \(f(ll))%) · ↩ copy · ⇥ all formats",
                          arg: h, icon: icon(swatch(c)), autocomplete: h, text: ItemText(copy: h, largetype: h), variables: ["action": "copy"]))
    }
} else if let c = parseColor(query) {
    let sw = swatch(c)
    for (label, value) in formats(c) {
        items.append(Item(uid: label, title: value, subtitle: "\(label) · ↩ copy", arg: value, icon: icon(sw),
                          text: ItemText(copy: value, largetype: value), variables: ["action": "copy"]))
    }
} else {
    items.append(message("Not a color: “\(query)”", "Try #FF8800, f80, rgb(255 136 0), hsl(32 100% 50%) or a CSS name like tomato", icon: "hint.png"))
}
output(items, skipKnowledge: true)
