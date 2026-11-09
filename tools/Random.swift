// Coin flip, dice and random choice for Alfred. Uses the system CSPRNG.
//   random flip | random roll "<2d6+1 | 20 | 5-10>" | random choose "<a, b, c>"
import Foundation

renderBundledIcons([
    ("icon.png", "dice", .systemPurple),
    ("heads.png", "h.circle.fill", .systemOrange),
    ("tails.png", "t.circle.fill", .systemTeal),
    ("die.png", "die.face.5", .systemPurple),
    ("choose.png", "shuffle", .systemPink),
    ("hint.png", "lightbulb", .systemYellow),
])

let args = CommandLine.arguments
let mode = args.count > 1 ? args[1] : "flip"
let query = (args.count > 2 ? args[2] : "").trimmingCharacters(in: .whitespaces)
var rng = SystemRandomNumberGenerator()

func result(_ title: String, _ subtitle: String, _ iconFile: String, large: String? = nil) -> Item {
    Item(title: title, subtitle: subtitle, arg: large ?? title, icon: icon(iconFile),
         text: ItemText(copy: title, largetype: large ?? title),
         mods: ["cmd": Mod(subtitle: "Copy “\(title)”", arg: title)])
}

switch mode {
case "flip":
    let n = max(1, min(Int(query) ?? 1, 1000))
    let flips = (0..<n).map { _ in Bool.random(using: &rng) }
    if n == 1 {
        let heads = flips[0]
        output([result(heads ? "Heads" : "Tails", "Return shows it large · ⌘Return copies · reopen to flip again", heads ? "heads.png" : "tails.png", large: heads ? "HEADS" : "TAILS")], skipKnowledge: true)
    } else {
        let h = flips.filter { $0 }.count
        let seq = flips.prefix(40).map { $0 ? "H" : "T" }.joined()
        output([result("\(h) heads · \(n - h) tails", seq + (n > 40 ? "…" : ""), h >= n - h ? "heads.png" : "tails.png")], skipKnowledge: true)
    }

case "roll":
    let q = query.lowercased().replacingOccurrences(of: " ", with: "")
    var dice = 1, sides = 6, bonus = 0, low = 1
    if q.isEmpty {
        // 1d6
    } else if let m = q.range(of: #"^(\d*)d(\d+)([+-]\d+)?$"#, options: .regularExpression), m.lowerBound == q.startIndex {
        let parts = q.split(separator: "d", maxSplits: 1, omittingEmptySubsequences: false)
        dice = Int(parts[0]) ?? 1
        let rest = String(parts[1])
        if let signIdx = rest.firstIndex(where: { $0 == "+" || $0 == "-" }) {
            sides = Int(rest[..<signIdx]) ?? 6
            bonus = Int(rest[signIdx...]) ?? 0
        } else { sides = Int(rest) ?? 6 }
    } else if q.range(of: #"^-?\d+(-|\.\.|to)-?\d+$"#, options: .regularExpression) != nil {
        let nums = q.replacingOccurrences(of: "to", with: " ").replacingOccurrences(of: "..", with: " ")
            .replacingOccurrences(of: #"(\d)-"#, with: "$1 ", options: .regularExpression).split(separator: " ").compactMap { Int($0) }
        if nums.count == 2 { low = min(nums[0], nums[1]); sides = max(nums[0], nums[1]) }
    } else if let n = Int(q) {
        sides = n
    } else {
        output([message("Try “roll”, “roll 2d6”, “roll d20+3”, “roll 100” or “roll 5-10”", icon: "hint.png")]); exit(0)
    }
    dice = max(1, min(dice, 100)); sides = max(low + 1, sides)
    let rolls = (0..<dice).map { _ in Int.random(in: low...sides, using: &rng) }
    let total = rolls.reduce(0, +) + bonus
    let spec = low != 1 ? "\(low)–\(sides)" : "\(dice)d\(sides)\(bonus == 0 ? "" : (bonus > 0 ? "+\(bonus)" : "\(bonus)"))"
    let detail = dice > 1 || bonus != 0 ? rolls.map(String.init).joined(separator: " + ") + (bonus == 0 ? "" : (bonus > 0 ? " + \(bonus)" : " − \(-bonus)")) : "Random number"
    output([result(String(total), "\(spec) · \(detail) · reopen to roll again", "die.png")], skipKnowledge: true)

default: // choose
    let separators = CharacterSet(charactersIn: ",;|\n")
    var options = query.components(separatedBy: separators).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    if options.count < 2, query.contains(" or ") {
        options = query.components(separatedBy: " or ").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
    if options.count < 2 {
        output([message("List options separated by commas or “or”", "e.g. “choose pizza, sushi, tacos” or “choose stay or go”", icon: "hint.png")]); exit(0)
    }
    options.shuffle(using: &rng)
    output([result(options[0], "Picked from \(options.count) · order: " + options.joined(separator: " → "), "choose.png")], skipKnowledge: true)
}
