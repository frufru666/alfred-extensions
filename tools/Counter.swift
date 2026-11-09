// Character & word counter for Alfred.
//   counter count "<text>"   Script Filter: stats for the typed text, else a fresh selection, else the clipboard
//   counter stash "<text>"   Universal Action: keep the selected text (newlines intact) and reopen Alfred on `cc`
import AppKit
import Foundation

renderBundledIcons([
    ("icon.png", "textformat.size", .systemIndigo),
    ("chars.png", "character.cursor.ibeam", .systemIndigo),
    ("words.png", "text.word.spacing", .systemIndigo),
    ("lines.png", "text.alignleft", .systemIndigo),
    ("bytes.png", "memorychip", .systemGray),
    ("time.png", "clock", .systemGray),
    ("empty.png", "doc.on.clipboard", .systemGray),
])

let args = CommandLine.arguments
let mode = args.count > 1 ? args[1] : "count"
let input = args.count > 2 ? args[2] : ""
let stash = cacheDir.appendingPathComponent("selection.txt")
let stashLifetime: TimeInterval = 20

if mode == "stash" {
    ensureDir(cacheDir)
    try? input.write(to: stash, atomically: true, encoding: .utf8)
    exit(0)
}

// Pick the text to count and say where it came from.
var text = input
var source = "Typed text"
if text.isEmpty {
    let attrs = try? FileManager.default.attributesOfItem(atPath: stash.path)
    if let date = attrs?[.modificationDate] as? Date, Date().timeIntervalSince(date) < stashLifetime,
       let s = try? String(contentsOf: stash, encoding: .utf8) {
        text = s; source = "Selected text"
    } else if let s = NSPasteboard.general.string(forType: .string), !s.isEmpty {
        text = s; source = "Clipboard"
    }
}

if text.isEmpty {
    output([message("Type or paste text after “cc”", "Empty query counts the clipboard · select text and use the “Count Characters” Universal Action", icon: "empty.png")])
    exit(0)
}

// MARK: - Counting

func count(_ s: String, _ unit: NSString.EnumerationOptions) -> Int {
    var n = 0
    (s as NSString).enumerateSubstrings(in: NSRange(location: 0, length: (s as NSString).length), options: [unit, .substringNotRequired]) { _, _, _, _ in n += 1 }
    return n
}

let characters = text.count                                            // grapheme clusters: 👩‍👩‍👧 = 1, é = 1
let noSpaces = text.filter { !$0.isWhitespace }.count
let words = count(text, .byWords)
let sentences = count(text, .bySentences)
let lineCount = text.isEmpty ? 0 : text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).count
let paragraphs = text.components(separatedBy: .newlines).split(whereSeparator: { $0.trimmingCharacters(in: .whitespaces).isEmpty }).count
let bytes = text.utf8.count
let utf16 = text.utf16.count
let scalars = text.unicodeScalars.count
let letters = text.filter { $0.isLetter }.count
let digits = text.filter { $0.isNumber }.count
let spaces = text.filter { $0.isWhitespace && !$0.isNewline }.count

func duration(words: Int, perMinute: Double) -> String {
    let secs = Int((Double(words) / perMinute * 60).rounded())
    if secs < 60 { return "\(max(secs, words > 0 ? 1 : 0)) s" }
    return "\(secs / 60) min \(secs % 60) s"
}

func n(_ v: Int) -> String { fmt(Double(v)) }

let preview: String = {
    let flat = text.replacingOccurrences(of: "\n", with: " ⏎ ").replacingOccurrences(of: "\t", with: " ⇥ ")
    return flat.count > 60 ? String(flat.prefix(60)) + "…" : flat
}()

let summary = """
Characters: \(characters)
Characters (no spaces): \(noSpaces)
Words: \(words)
Sentences: \(sentences)
Lines: \(lineCount)
Paragraphs: \(paragraphs)
Bytes (UTF-8): \(bytes)
"""

func row(_ id: String, _ value: Int, _ label: String, _ detail: String, _ iconFile: String) -> Item {
    Item(uid: id, title: "\(n(value)) \(label)", subtitle: detail, arg: String(value), icon: icon(iconFile),
         text: ItemText(copy: String(value), largetype: summary),
         mods: ["cmd": Mod(subtitle: "Copy all counts", arg: summary)])
}

var items = [
    row("chars", characters, characters == 1 ? "character" : "characters", "\(source): “\(preview)”", "chars.png"),
    row("nospace", noSpaces, "without spaces", "\(n(letters)) letters · \(n(digits)) digits · \(n(spaces)) spaces", "chars.png"),
    row("words", words, words == 1 ? "word" : "words", "\(n(sentences)) sentences · reading \(duration(words: words, perMinute: 238)) · speaking \(duration(words: words, perMinute: 150))", "words.png"),
    row("lines", lineCount, lineCount == 1 ? "line" : "lines", "\(n(paragraphs)) paragraphs", "lines.png"),
    row("bytes", bytes, "bytes", "UTF-8 · \(n(utf16)) UTF-16 units (JavaScript length) · \(n(scalars)) code points", "bytes.png"),
]
if source == "Typed text" && lineCount <= 1 {
    // Typed queries can't contain newlines, so the line/paragraph row is noise.
    items.remove(at: 3)
}
output(items, skipKnowledge: true)
