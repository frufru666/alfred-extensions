// Percent calculator for Alfred. Forgiving input: it extracts the numbers and percentages,
// computes every sensible reading, and ranks them by the words in the query.
import Foundation

renderBundledIcons([
    ("icon.png", "percent", .systemBlue),
    ("up.png", "arrow.up.right", .systemGreen),
    ("down.png", "arrow.down.right", .systemRed),
    ("equal.png", "equal", .systemGray),
    ("hint.png", "lightbulb", .systemYellow),
])

struct Token { var value: Double; var percent: Bool; var sign: Character?; var start: Int }

struct Result {
    var id: String
    var title: String
    var subtitle: String
    var copy: String          // what Return copies
    var sentence: String      // what ⌘Return copies
    var icon = "icon.png"
    var score = 0
}

let rawQuery = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ""

// MARK: - Parsing

func normalize(_ s: String) -> String {
    var q = " " + s.lowercased() + " "
    for (a, b) in [("−", "-"), ("–", "-"), ("—", "-"), ("→", " to "), ("->", " to "), ("=>", " to "),
                   ("percentage", "%"), ("percent", "%"), ("pct", "%"), ("per cent", "%"), ("‰", "%"),
                   (" vs. ", " vs "), (" versus ", " vs "), ("÷", "/")] {
        q = q.replacingOccurrences(of: a, with: b)
    }
    return q
}

func tokens(_ q: String) -> (tokens: [Token], words: String) {
    // sign, number (with , or . separators), optional k/m suffix, optional %
    let re = try! NSRegularExpression(pattern: #"([+-]?)\s*(\d[\d,]*(?:\.\d+)?|\.\d+)\s*([km](?![a-z]))?\s*(%?)"#)
    let ns = q as NSString
    var out: [Token] = []
    var words = q
    for m in re.matches(in: q, range: NSRange(location: 0, length: ns.length)) {
        let sign = ns.substring(with: m.range(at: 1))
        let numText = ns.substring(with: m.range(at: 2)) + (m.range(at: 3).location != NSNotFound ? ns.substring(with: m.range(at: 3)) : "")
        guard let v = parseNumber(numText) else { continue }
        out.append(Token(value: v, percent: ns.substring(with: m.range(at: 4)) == "%", sign: sign.first, start: m.range.location))
        words = words.replacingOccurrences(of: ns.substring(with: m.range), with: " # ")
    }
    return (out, words)
}

func has(_ words: String, _ list: [String]) -> Bool {
    list.contains { w in words.range(of: #"(^|[^a-z])"# + NSRegularExpression.escapedPattern(for: w) + #"([^a-z]|$)"#, options: .regularExpression) != nil }
}

// MARK: - Formatting

func pctText(_ v: Double, signed: Bool = false) -> String {
    let s = fmt(v, digits: 2)
    return (signed && v > 0 ? "+" : "") + s + "%"
}
func num(_ v: Double) -> String { fmt(v, digits: 4) }

// MARK: - Calculations

func onePercent(n: Double, p: Double, sign: Character?, words: String, percentFirst: Bool) -> [Result] {
    let r = p / 100
    var rs: [Result] = []
    let of = n * r, plus = n * (1 + r), minus = n * (1 - r)
    rs.append(Result(id: "of", title: num(of), subtitle: "\(pctText(p)) of \(num(n))", copy: plain(of), sentence: "\(pctText(p)) of \(num(n)) = \(num(of))"))
    rs.append(Result(id: "plus", title: num(plus), subtitle: "\(num(n)) + \(pctText(p))  (adds \(num(of)))", copy: plain(plus), sentence: "\(num(n)) + \(pctText(p)) = \(num(plus))", icon: "up.png"))
    rs.append(Result(id: "minus", title: num(minus), subtitle: "\(num(n)) − \(pctText(p))  (saves \(num(of)))", copy: plain(minus), sentence: "\(num(n)) − \(pctText(p)) = \(num(minus))", icon: "down.png"))
    if p != 0 {
        let whole = n / r
        rs.append(Result(id: "whole", title: num(whole), subtitle: "\(num(n)) is \(pctText(p)) of \(num(whole))", copy: plain(whole), sentence: "\(num(n)) is \(pctText(p)) of \(num(whole))", icon: "equal.png"))
    }
    let before = n / (1 + r)
    rs.append(Result(id: "before-plus", title: num(before), subtitle: "Before a \(pctText(p)) increase: \(num(before)) + \(pctText(p)) = \(num(n))", copy: plain(before), sentence: "\(num(before)) + \(pctText(p)) = \(num(n))", icon: "up.png"))
    if p < 100 {
        let beforeMinus = n / (1 - r)
        rs.append(Result(id: "before-minus", title: num(beforeMinus), subtitle: "Before a \(pctText(p)) discount: \(num(beforeMinus)) − \(pctText(p)) = \(num(n))", copy: plain(beforeMinus), sentence: "\(num(beforeMinus)) − \(pctText(p)) = \(num(n))", icon: "down.png"))
    }

    let reverse = has(words, ["before", "original", "originally", "was", "incl", "including", "inclusive", "gross", "pre", "without", "excl", "excluding", "net"])
    let up = sign == "+" || has(words, ["plus", "add", "added", "increase", "increased", "raise", "raised", "markup", "tax", "vat", "tip", "with", "more", "up", "grow", "growth", "rise", "interest", "after"])
    let down = sign == "-" || has(words, ["minus", "off", "discount", "discounted", "less", "decrease", "decreased", "reduce", "reduced", "sale", "cut", "down", "drop", "fewer", "lower"])
    // "30 is 20% of what", "20% of what is 30" → find the whole. "what is 20% of 150" stays "of".
    let ofWhat = words.contains("of what") || words.contains("of which") || has(words, ["whole", "total of"])
    func bump(_ id: String, _ by: Int) { if let i = rs.firstIndex(where: { $0.id == id }) { rs[i].score += by } }

    if ofWhat { bump("whole", 100) }
    if reverse && down { bump("before-minus", 90) }
    else if reverse { bump("before-plus", 90) }
    else if down { bump("minus", 80) }
    else if up { bump("plus", 80) }
    if has(words, ["of"]) && !ofWhat { bump("of", 70) }
    if percentFirst { bump("of", 10) }
    // default order: of, plus, minus, whole, before…
    for (i, id) in ["of", "plus", "minus", "whole", "before-plus", "before-minus"].enumerated() { bump(id, 6 - i) }
    return rs
}

func twoNumbers(a: Double, b: Double, words: String, slash: Bool) -> [Result] {
    var rs: [Result] = []
    if a != 0 {
        let ch = (b - a) / abs(a) * 100
        let kind = ch > 0 ? "Increase" : ch < 0 ? "Decrease" : "No change"
        rs.append(Result(id: "change", title: pctText(ch, signed: true), subtitle: "\(kind) from \(num(a)) to \(num(b))  (\(b - a >= 0 ? "+" : "")\(num(b - a)))", copy: pctText(ch).replacingOccurrences(of: "−", with: "-"), sentence: "\(num(a)) → \(num(b)) = \(pctText(ch, signed: true))", icon: ch > 0 ? "up.png" : ch < 0 ? "down.png" : "equal.png"))
    }
    if b != 0 {
        let ratio = a / b * 100
        rs.append(Result(id: "ratio", title: pctText(ratio), subtitle: "\(num(a)) is \(pctText(ratio)) of \(num(b))", copy: plain(ratio, digits: 4) + "%", sentence: "\(num(a)) is \(pctText(ratio)) of \(num(b))", icon: "equal.png"))
    }
    if a + b != 0 {
        let diff = abs(a - b) / ((a + b) / 2) * 100
        rs.append(Result(id: "diff", title: pctText(abs(diff)), subtitle: "Percent difference between \(num(a)) and \(num(b))  (relative to their average)", copy: plain(abs(diff), digits: 4) + "%", sentence: "Difference between \(num(a)) and \(num(b)) = \(pctText(abs(diff)))", icon: "equal.png"))
    }
    if a != 0 {
        let ratio2 = b / a * 100
        rs.append(Result(id: "ratio2", title: pctText(ratio2), subtitle: "\(num(b)) is \(pctText(ratio2)) of \(num(a))", copy: plain(ratio2, digits: 4) + "%", sentence: "\(num(b)) is \(pctText(ratio2)) of \(num(a))", icon: "equal.png"))
    }
    if b != 0 {
        let back = (a - b) / abs(b) * 100
        rs.append(Result(id: "change-back", title: pctText(back, signed: true), subtitle: "From \(num(b)) back to \(num(a))", copy: plain(back, digits: 4) + "%", sentence: "\(num(b)) → \(num(a)) = \(pctText(back, signed: true))", icon: back > 0 ? "up.png" : "down.png"))
    }
    func bump(_ id: String, _ by: Int) { if let i = rs.firstIndex(where: { $0.id == id }) { rs[i].score += by } }
    if slash || words.contains("%") || has(words, ["of", "what", "share", "portion", "out"]) { bump("ratio", 80) }
    if has(words, ["diff", "difference", "vs", "between", "compare", "compared", "apart"]) { bump("diff", 90) }
    if has(words, ["to", "from", "change", "changed", "increase", "decrease", "grow", "growth", "drop", "rise", "went", "became", "now", "then"]) { bump("change", 85) }
    for (i, id) in ["change", "ratio", "diff", "ratio2", "change-back"].enumerated() { bump(id, 5 - i) }
    return rs
}

func twoPercents(_ p1: Double, _ p2: Double, words: String) -> [Result] {
    var rs: [Result] = []
    let pts = p2 - p1
    rs.append(Result(id: "points", title: "\(pts >= 0 ? "+" : "")\(fmt(pts, digits: 2)) pp", subtitle: "Change from \(pctText(p1)) to \(pctText(p2)) in percentage points", copy: plain(pts, digits: 4), sentence: "\(pctText(p1)) → \(pctText(p2)) = \(pts >= 0 ? "+" : "")\(fmt(pts, digits: 2)) percentage points", icon: pts >= 0 ? "up.png" : "down.png"))
    if p1 != 0 {
        let rel = pts / abs(p1) * 100
        rs.append(Result(id: "relative", title: pctText(rel, signed: true), subtitle: "Relative change from \(pctText(p1)) to \(pctText(p2))", copy: plain(rel, digits: 4) + "%", sentence: "\(pctText(p1)) → \(pctText(p2)) = \(pctText(rel, signed: true)) relative", icon: rel >= 0 ? "up.png" : "down.png"))
    }
    let product = p1 * p2 / 100
    rs.append(Result(id: "of", title: pctText(product), subtitle: "\(pctText(p1)) of \(pctText(p2))", copy: plain(product, digits: 4) + "%", sentence: "\(pctText(p1)) of \(pctText(p2)) = \(pctText(product))"))
    let compound = ((1 + p1 / 100) * (1 + p2 / 100) - 1) * 100
    rs.append(Result(id: "compound", title: pctText(compound, signed: true), subtitle: "\(pctText(p1, signed: true)) then \(pctText(p2, signed: true)) combined", copy: plain(compound, digits: 4) + "%", sentence: "\(pctText(p1, signed: true)) then \(pctText(p2, signed: true)) = \(pctText(compound, signed: true)) total", icon: compound >= 0 ? "up.png" : "down.png"))
    func bump(_ id: String, _ by: Int) { if let i = rs.firstIndex(where: { $0.id == id }) { rs[i].score += by } }
    if has(words, ["of"]) { bump("of", 80) }
    if has(words, ["then", "and", "compound", "combined", "after", "plus"]) { bump("compound", 80) }
    if has(words, ["relative"]) { bump("relative", 80) }
    for (i, id) in ["points", "relative", "of", "compound"].enumerated() { bump(id, 4 - i) }
    return rs
}

func single(_ t: Token) -> [Result] {
    if t.percent {
        let d = t.value / 100
        return [Result(id: "decimal", title: fmt(d, digits: 6), subtitle: "\(pctText(t.value)) as a decimal · add a number, e.g. “\(pctText(t.value)) of 80”", copy: plain(d, digits: 8), sentence: "\(pctText(t.value)) = \(fmt(d, digits: 6))", icon: "equal.png")]
    }
    let p = t.value * 100
    return [Result(id: "aspercent", title: pctText(p), subtitle: "\(num(t.value)) as a percentage · add another number to compare", copy: plain(p, digits: 4) + "%", sentence: "\(num(t.value)) = \(pctText(p))", icon: "equal.png")]
}

// MARK: - Main

let examples: [(String, String)] = [
    ("20% of 150", "Part of a number"),
    ("150 + 20%", "Add a percentage (tax, tip, markup) · also “150 plus 20%”"),
    ("150 - 20%", "Subtract a percentage (discount) · also “20% off 150”"),
    ("100 to 120", "Percent increase or decrease from one number to another"),
    ("30 of 150", "What percent one number is of another · also “30/150”"),
    ("30 is 20% of what", "Find the whole from a part"),
    ("120 before 20%", "Original price before a 20% increase · “… before 20% off” for discounts"),
    ("100 vs 120", "Percent difference between two numbers"),
    ("5% to 7%", "Percentage points and relative change"),
]

let q = normalize(rawQuery)
let (toks, words) = tokens(q)
var results: [Result] = []

switch (toks.filter { $0.percent }.count, toks.filter { !$0.percent }.count) {
case (0, 0):
    output(examples.map { ex in
        Item(title: ex.0, subtitle: ex.1, valid: false, icon: icon("hint.png"), autocomplete: ex.0)
    })
    exit(0)
case (1, 0), (0, 1):
    results = single(toks[0])
case (1, 1):
    let p = toks.first { $0.percent }!, n = toks.first { !$0.percent }!
    // A sign right before the percentage is an operator (150 - 20%), not a negative rate.
    let sign = (p.sign == "+" || p.sign == "-") && n.start < p.start ? p.sign : nil
    let pv = sign == nil && p.sign == "-" ? -p.value : p.value
    let nv = n.sign == "-" ? -n.value : n.value
    results = onePercent(n: nv, p: pv, sign: sign, words: words, percentFirst: p.start < n.start)
case (0, 2):
    let a = toks[0].sign == "-" ? -toks[0].value : toks[0].value
    let b = toks[1].sign == "-" ? -toks[1].value : toks[1].value
    results = twoNumbers(a: a, b: b, words: words, slash: q.contains("/"))
case (2, 0):
    let p1 = toks[0].sign == "-" ? -toks[0].value : toks[0].value
    let p2 = toks[1].sign == "-" ? -toks[1].value : toks[1].value
    results = twoPercents(p1, p2, words: words)
default:
    output([message("Use one or two numbers", "e.g. “20% of 150”, “100 to 120”, “150 - 15%” · clear the query to see all examples", icon: "hint.png")])
    exit(0)
}

let items = results.sorted { $0.score > $1.score }.map { r in
    Item(uid: r.id, title: r.title, subtitle: r.subtitle, arg: r.copy, icon: icon(r.icon),
         text: ItemText(copy: r.copy, largetype: r.sentence),
         mods: ["cmd": Mod(subtitle: "Copy “\(r.sentence)”", arg: r.sentence)])
}
output(items, skipKnowledge: true)
