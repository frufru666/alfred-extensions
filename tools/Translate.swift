// Translator for Alfred: DeepL when an API key is configured, Google's keyless endpoint otherwise.
//   translate "<text>"            auto-detect → primary language (or secondary if already in primary)
//   translate "<text> >de"        explicit target; ">de" may also come first
import Foundation

renderBundledIcons([
    ("icon.png", "character.bubble", .systemBlue),
    ("result.png", "text.bubble", .systemBlue),
    ("alt.png", "text.bubble", .systemGray),
    ("hint.png", "lightbulb", .systemYellow),
    ("warning.png", "exclamationmark.triangle", .systemYellow),
])

let rawQuery = (CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "").trimmingCharacters(in: .whitespaces)
let primary = (config("primary") ?? "en").lowercased()
let secondary = (config("secondary") ?? "de").lowercased()
let deeplKey = config("deepl_key")
let engineChoice = config("engine") ?? "auto"
let useDeepL = engineChoice == "deepl" || (engineChoice == "auto" && deeplKey != nil)

func languageName(_ code: String) -> String {
    let base = String(code.lowercased().prefix(2))
    return Locale(identifier: "en").localizedString(forLanguageCode: base)?.capitalized ?? code.uppercased()
}

struct Translation { var text: String; var detected: String; var target: String; var engine: String }

enum TranslateError: Error { case noKey, message(String) }

func deepL(_ text: String, to target: String) throws -> Translation {
    guard let key = deeplKey else { throw TranslateError.noKey }
    let host = key.hasSuffix(":fx") ? "https://api-free.deepl.com" : "https://api.deepl.com"
    // DeepL wants regional variants for English and Portuguese targets.
    let t = ["en": config("english_variant") ?? "EN-GB", "pt": "PT-PT"][target] ?? target.uppercased()
    let body = try JSONSerialization.data(withJSONObject: ["text": [text], "target_lang": t])
    let data: Data
    do {
        data = try fetch(URL(string: host + "/v2/translate")!, method: "POST",
                         headers: ["Authorization": "DeepL-Auth-Key \(key)", "Content-Type": "application/json"], body: body)
    } catch HTTPError.status(let code, _) {
        let reason = [403: "DeepL rejected the API key", 456: "DeepL monthly quota used up", 429: "Too many DeepL requests, slow down"][code] ?? "DeepL error \(code)"
        throw TranslateError.message(reason)
    }
    guard let o = try JSONSerialization.jsonObject(with: data) as? [String: Any],
          let tr = (o["translations"] as? [[String: Any]])?.first, let out = tr["text"] as? String else { throw HTTPError.decode }
    return Translation(text: out, detected: (tr["detected_source_language"] as? String ?? "").lowercased(), target: target, engine: "DeepL")
}

func google(_ text: String, to target: String) throws -> Translation {
    let url = URL(string: "https://translate.googleapis.com/translate_a/single?client=gtx&sl=auto&tl=\(target)&dt=t&q=\(urlEncode(text))")!
    guard let arr = try fetchJSON(url) as? [Any], let segs = arr.first as? [[Any]] else { throw HTTPError.decode }
    let out = segs.compactMap { $0.first as? String }.joined()
    return Translation(text: out, detected: (arr.count > 2 ? arr[2] as? String : nil) ?? "", target: target, engine: "Google")
}

func translate(_ text: String, to target: String) throws -> Translation {
    useDeepL ? try deepL(text, to: target) : try google(text, to: target)
}

// MARK: - Parse ">xx" target

var text = rawQuery
var explicitTarget: String?
if let r = text.range(of: #"(^|\s)>\s?([a-zA-Z]{2})(-[a-zA-Z]{2})?(\s|$)"#, options: .regularExpression) {
    explicitTarget = text[r].trimmingCharacters(in: .whitespaces).dropFirst().trimmingCharacters(in: .whitespaces).lowercased()
    text.removeSubrange(r)
    text = text.trimmingCharacters(in: .whitespaces)
}

if text.isEmpty {
    output([
        message("Type text to translate", "Auto-detects · into \(languageName(primary)), or \(languageName(secondary)) if it's already \(languageName(primary)) · engine: \(useDeepL ? "DeepL" : "Google")", icon: "hint.png"),
        Item(title: "Pick a target with >code", subtitle: "e.g. “good morning >fr” or “>es where is the station”", valid: false, icon: icon("hint.png"), autocomplete: ">fr "),
    ])
    exit(0)
}

func webURL(_ t: Translation, _ source: String) -> String {
    t.engine == "DeepL"
        ? "https://www.deepl.com/translator#\(t.detected.isEmpty ? "auto" : t.detected)/\(t.target)/\(urlEncode(source))"
        : "https://translate.google.com/?sl=auto&tl=\(t.target)&text=\(urlEncode(source))&op=translate"
}

func item(_ t: Translation, _ source: String, alt: Bool = false) -> Item {
    let from = t.detected.isEmpty ? "Auto" : languageName(t.detected)
    return Item(uid: alt ? "alt" : "main", title: t.text, subtitle: "\(from) → \(languageName(t.target)) · \(t.engine) · ↩ copy · ⌘↩ paste · ⌥↩ open in browser",
                arg: t.text, icon: icon(alt ? "alt.png" : "result.png"), text: ItemText(copy: t.text, largetype: t.text),
                mods: ["cmd": Mod(subtitle: "Paste into the frontmost app", arg: t.text, variables: ["action": "paste"]),
                       "alt": Mod(subtitle: "Open in \(t.engine == "DeepL" ? "DeepL" : "Google Translate")", arg: webURL(t, source), variables: ["action": "open"])],
                variables: ["action": "copy"])
}

do {
    var items: [Item] = []
    if let target = explicitTarget {
        items.append(item(try translate(text, to: target), text))
    } else {
        var first = try translate(text, to: primary)
        if first.detected.hasPrefix(primary) || first.text.caseInsensitiveCompare(text) == .orderedSame {
            let second = try translate(text, to: secondary)
            items.append(item(second, text))
            first.detected = second.detected
            if first.text.caseInsensitiveCompare(text) != .orderedSame { items.append(item(first, text, alt: true)) }
        } else {
            items.append(item(first, text))
            if !first.detected.hasPrefix(secondary) { items.append(item(try translate(text, to: secondary), text, alt: true)) }
        }
    }
    output(items, skipKnowledge: true)
} catch TranslateError.message(let m) {
    output([message(m, "Check the DeepL key in Configure Workflow, or set Engine to Google", icon: "warning.png")])
} catch {
    output([message("Translation failed", "\(error) · check your connection", icon: "warning.png")])
}
