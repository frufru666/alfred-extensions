// Unit and currency converter for Alfred.
//   convert "<5 km in mi | 100f c | 1 gb | $20 to eur | 50€ czk>"
import Foundation

renderBundledIcons([
    ("icon.png", "arrow.left.arrow.right", .systemGreen),
    ("unit.png", "ruler", .systemGreen),
    ("temp.png", "thermometer.medium", .systemOrange),
    ("money.png", "banknote", .systemGreen),
    ("data.png", "externaldrive", .systemBlue),
    ("time.png", "clock", .systemTeal),
    ("hint.png", "lightbulb", .systemYellow),
    ("warning.png", "exclamationmark.triangle", .systemYellow),
])

let query = (CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "").trimmingCharacters(in: .whitespaces)

// MARK: - Units

struct UnitDef { let dim: Dimension; let name: String; let category: String }

let day = UnitDuration(symbol: "d", converter: UnitConverterLinear(coefficient: 86400))
let week = UnitDuration(symbol: "wk", converter: UnitConverterLinear(coefficient: 604800))
let year = UnitDuration(symbol: "yr", converter: UnitConverterLinear(coefficient: 31557600))
let month = UnitDuration(symbol: "mo", converter: UnitConverterLinear(coefficient: 2629800))
let stone = UnitMass(symbol: "st", converter: UnitConverterLinear(coefficient: 6.35029318))
let lPer100 = UnitFuelEfficiency.litersPer100Kilometers
let tsp = UnitVolume.teaspoons, tbsp = UnitVolume.tablespoons

/// alias → unit. Aliases are matched after lowercasing and removing spaces, dots and "°".
let units: [([String], Dimension, String, String)] = [
    // Length
    (["mm", "millimeter", "millimetre"], UnitLength.millimeters, "mm", "Length"),
    (["cm", "centimeter", "centimetre"], UnitLength.centimeters, "cm", "Length"),
    (["m", "meter", "metre"], UnitLength.meters, "m", "Length"),
    (["km", "kilometer", "kilometre", "kms"], UnitLength.kilometers, "km", "Length"),
    (["in", "inch", "inches", "\""], UnitLength.inches, "in", "Length"),
    (["ft", "foot", "feet", "'"], UnitLength.feet, "ft", "Length"),
    (["yd", "yard"], UnitLength.yards, "yd", "Length"),
    (["mi", "mile"], UnitLength.miles, "mi", "Length"),
    (["nmi", "nauticalmile"], UnitLength.nauticalMiles, "nmi", "Length"),
    (["µm", "um", "micrometer", "micron"], UnitLength.micrometers, "µm", "Length"),
    (["ly", "lightyear"], UnitLength.lightyears, "ly", "Length"),
    // Mass
    (["mg", "milligram"], UnitMass.milligrams, "mg", "Mass"),
    (["g", "gram", "gramme", "gr"], UnitMass.grams, "g", "Mass"),
    (["kg", "kilo", "kilogram", "kgs"], UnitMass.kilograms, "kg", "Mass"),
    (["t", "tonne", "ton", "metricton"], UnitMass.metricTons, "t", "Mass"),
    (["oz", "ounce"], UnitMass.ounces, "oz", "Mass"),
    (["lb", "lbs", "pound"], UnitMass.pounds, "lb", "Mass"),
    (["st", "stone"], stone, "st", "Mass"),
    // Volume
    (["ml", "milliliter", "millilitre"], UnitVolume.milliliters, "ml", "Volume"),
    (["cl", "centiliter", "centilitre"], UnitVolume.centiliters, "cl", "Volume"),
    (["dl", "deciliter", "decilitre"], UnitVolume.deciliters, "dl", "Volume"),
    (["l", "liter", "litre", "ltr"], UnitVolume.liters, "l", "Volume"),
    (["m3", "cubicmeter", "cubicmetre"], UnitVolume.cubicMeters, "m³", "Volume"),
    (["tsp", "teaspoon"], tsp, "tsp", "Volume"),
    (["tbsp", "tablespoon"], tbsp, "tbsp", "Volume"),
    (["cup"], UnitVolume.cups, "cup", "Volume"),
    (["floz", "fluidounce"], UnitVolume.fluidOunces, "fl oz", "Volume"),
    (["pt", "pint"], UnitVolume.pints, "pt", "Volume"),
    (["qt", "quart"], UnitVolume.quarts, "qt", "Volume"),
    (["gal", "gallon"], UnitVolume.gallons, "gal", "Volume"),
    (["impgal", "imperialgallon", "ukgal"], UnitVolume.imperialGallons, "imp gal", "Volume"),
    // Temperature
    (["c", "celsius", "centigrade", "degc"], UnitTemperature.celsius, "°C", "Temperature"),
    (["f", "fahrenheit", "degf"], UnitTemperature.fahrenheit, "°F", "Temperature"),
    (["k", "kelvin"], UnitTemperature.kelvin, "K", "Temperature"),
    // Area
    (["mm2", "sqmm"], UnitArea.squareMillimeters, "mm²", "Area"),
    (["cm2", "sqcm"], UnitArea.squareCentimeters, "cm²", "Area"),
    (["m2", "sqm", "squaremeter", "squaremetre"], UnitArea.squareMeters, "m²", "Area"),
    (["km2", "sqkm"], UnitArea.squareKilometers, "km²", "Area"),
    (["ha", "hectare"], UnitArea.hectares, "ha", "Area"),
    (["acre", "ac"], UnitArea.acres, "acre", "Area"),
    (["ft2", "sqft", "squarefoot", "squarefeet"], UnitArea.squareFeet, "ft²", "Area"),
    (["in2", "sqin"], UnitArea.squareInches, "in²", "Area"),
    (["mi2", "sqmi"], UnitArea.squareMiles, "mi²", "Area"),
    // Speed
    (["m/s", "mps", "ms-1"], UnitSpeed.metersPerSecond, "m/s", "Speed"),
    (["km/h", "kmh", "kph", "kmph"], UnitSpeed.kilometersPerHour, "km/h", "Speed"),
    (["mph", "mi/h"], UnitSpeed.milesPerHour, "mph", "Speed"),
    (["kn", "knot", "kt"], UnitSpeed.knots, "kn", "Speed"),
    // Duration
    (["ms", "millisecond"], UnitDuration.milliseconds, "ms", "Time"),
    (["s", "sec", "second", "secs"], UnitDuration.seconds, "s", "Time"),
    (["min", "minute", "mins"], UnitDuration.minutes, "min", "Time"),
    (["h", "hr", "hour", "hrs"], UnitDuration.hours, "h", "Time"),
    (["d", "day"], day, "days", "Time"),
    (["wk", "week"], week, "weeks", "Time"),
    (["mo", "month"], month, "months", "Time"),
    (["yr", "year", "y"], year, "years", "Time"),
    // Data (bytes unless it says bit)
    (["bit"], UnitInformationStorage.bits, "bit", "Data"),
    (["kbit", "kb/s", "kbps"], UnitInformationStorage.kilobits, "kbit", "Data"),
    (["mbit", "mbps", "mb/s"], UnitInformationStorage.megabits, "Mbit", "Data"),
    (["gbit", "gbps"], UnitInformationStorage.gigabits, "Gbit", "Data"),
    (["b", "byte"], UnitInformationStorage.bytes, "B", "Data"),
    (["kb", "kilobyte"], UnitInformationStorage.kilobytes, "KB", "Data"),
    (["mb", "megabyte"], UnitInformationStorage.megabytes, "MB", "Data"),
    (["gb", "gigabyte", "gig"], UnitInformationStorage.gigabytes, "GB", "Data"),
    (["tb", "terabyte"], UnitInformationStorage.terabytes, "TB", "Data"),
    (["pb", "petabyte"], UnitInformationStorage.petabytes, "PB", "Data"),
    (["kib", "kibibyte"], UnitInformationStorage.kibibytes, "KiB", "Data"),
    (["mib", "mebibyte"], UnitInformationStorage.mebibytes, "MiB", "Data"),
    (["gib", "gibibyte"], UnitInformationStorage.gibibytes, "GiB", "Data"),
    (["tib", "tebibyte"], UnitInformationStorage.tebibytes, "TiB", "Data"),
    // Energy
    (["j", "joule"], UnitEnergy.joules, "J", "Energy"),
    (["kj", "kilojoule"], UnitEnergy.kilojoules, "kJ", "Energy"),
    (["cal", "calorie"], UnitEnergy.calories, "cal", "Energy"),
    (["kcal", "kilocalorie"], UnitEnergy.kilocalories, "kcal", "Energy"),
    (["wh", "watthour"], UnitEnergy(symbol: "Wh", converter: UnitConverterLinear(coefficient: 3600)), "Wh", "Energy"),
    (["kwh", "kilowatthour"], UnitEnergy.kilowattHours, "kWh", "Energy"),
    // Pressure
    (["pa", "pascal"], UnitPressure.newtonsPerMetersSquared, "Pa", "Pressure"),
    (["hpa", "hectopascal", "mbar", "millibar"], UnitPressure.hectopascals, "hPa", "Pressure"),
    (["kpa", "kilopascal"], UnitPressure.kilopascals, "kPa", "Pressure"),
    (["bar"], UnitPressure.bars, "bar", "Pressure"),
    (["psi"], UnitPressure.poundsForcePerSquareInch, "psi", "Pressure"),
    (["atm", "atmosphere"], UnitPressure(symbol: "atm", converter: UnitConverterLinear(coefficient: 101325)), "atm", "Pressure"),
    (["mmhg"], UnitPressure.millimetersOfMercury, "mmHg", "Pressure"),
    // Power
    (["w", "watt"], UnitPower.watts, "W", "Power"),
    (["kw", "kilowatt"], UnitPower.kilowatts, "kW", "Power"),
    (["hp", "horsepower", "bhp"], UnitPower.horsepower, "hp", "Power"),
    (["ps", "metrichorsepower"], UnitPower(symbol: "PS", converter: UnitConverterLinear(coefficient: 735.49875)), "PS", "Power"),
    // Angle
    (["deg", "degree", "°"], UnitAngle.degrees, "°", "Angle"),
    (["rad", "radian"], UnitAngle.radians, "rad", "Angle"),
    (["turn", "rev", "revolution"], UnitAngle.revolutions, "turns", "Angle"),
    // Frequency
    (["hz", "hertz"], UnitFrequency.hertz, "Hz", "Frequency"),
    (["khz"], UnitFrequency.kilohertz, "kHz", "Frequency"),
    (["mhz"], UnitFrequency.megahertz, "MHz", "Frequency"),
    (["ghz"], UnitFrequency.gigahertz, "GHz", "Frequency"),
    // Fuel
    (["l/100km", "l100km", "lper100km"], lPer100, "l/100 km", "Fuel"),
    (["mpg"], UnitFuelEfficiency.milesPerGallon, "mpg (US)", "Fuel"),
    (["mpguk", "ukmpg", "impmpg"], UnitFuelEfficiency.milesPerImperialGallon, "mpg (UK)", "Fuel"),
]

var unitIndex: [String: UnitDef] = [:]
for (aliases, dim, name, cat) in units { for a in aliases { unitIndex[a] = UnitDef(dim: dim, name: name, category: cat) } }

/// Common targets per category, shown when no target unit is typed (the source unit is skipped).
let popular: [String: [String]] = [
    "Length": ["km", "m", "cm", "mm", "mi", "ft", "in", "yd"],
    "Mass": ["kg", "g", "lb", "oz", "st", "t"],
    "Volume": ["l", "ml", "gal", "floz", "cup", "tbsp", "tsp", "impgal"],
    "Temperature": ["c", "f", "k"],
    "Area": ["m2", "ft2", "ha", "acre", "km2", "mi2"],
    "Speed": ["km/h", "mph", "m/s", "kn"],
    "Time": ["s", "min", "h", "d", "wk", "yr"],
    "Data": ["mb", "gb", "kb", "tb", "mib", "gib", "mbit"],
    "Energy": ["kcal", "kj", "kwh", "j"],
    "Pressure": ["bar", "psi", "kpa", "atm", "hpa"],
    "Power": ["kw", "hp", "ps", "w"],
    "Angle": ["deg", "rad", "turn"],
    "Frequency": ["hz", "khz", "mhz", "ghz"],
    "Fuel": ["l/100km", "mpg", "mpguk"],
]

func lookupUnit(_ raw: String) -> UnitDef? {
    var s = raw.lowercased().replacingOccurrences(of: "°", with: "").replacingOccurrences(of: "²", with: "2")
        .replacingOccurrences(of: "³", with: "3").replacingOccurrences(of: "^", with: "").replacingOccurrences(of: ".", with: "")
    if raw == "°" { s = "°" }
    s = s.replacingOccurrences(of: "square", with: "sq").replacingOccurrences(of: "cubic", with: "cubic")
        .replacingOccurrences(of: " per ", with: "/").replacingOccurrences(of: " ", with: "")
    if s.hasPrefix("sq"), let base = unitIndex[String(s.dropFirst(2))], base.category == "Length" { s = "sq" + base.name }
    if let u = unitIndex[s] { return u }
    if s.hasSuffix("es"), let u = unitIndex[String(s.dropLast(2))] { return u }
    if s.hasSuffix("s"), let u = unitIndex[String(s.dropLast())] { return u }
    return nil
}

// MARK: - Currency

let currencySymbols: [String: String] = ["$": "USD", "€": "EUR", "£": "GBP", "¥": "JPY", "₹": "INR", "₩": "KRW", "₺": "TRY",
                                         "₽": "RUB", "kč": "CZK", "zł": "PLN", "ft": "HUF", "chf": "CHF", "fr": "CHF", "₪": "ILS", "r$": "BRL"]
let currencyNames: [String: String] = ["dollar": "USD", "dollars": "USD", "euro": "EUR", "euros": "EUR", "pound": "GBP", "pounds": "GBP",
                                       "yen": "JPY", "crown": "CZK", "crowns": "CZK", "koruna": "CZK", "korun": "CZK", "zloty": "PLN",
                                       "forint": "HUF", "franc": "CHF", "francs": "CHF", "bucks": "USD", "quid": "GBP"]

func loadRates() -> (rates: [String: Double], date: String)? {
    let file = cacheDir.appendingPathComponent("rates.json")
    let attrs = try? FileManager.default.attributesOfItem(atPath: file.path)
    let age = (attrs?[.modificationDate] as? Date).map { Date().timeIntervalSince($0) } ?? .infinity
    var data = try? Data(contentsOf: file)
    if age > 12 * 3600 || data == nil {
        if let fresh = try? fetch(URL(string: "https://api.frankfurter.dev/v1/latest?base=EUR")!, timeout: 4) {
            ensureDir(cacheDir); try? fresh.write(to: file); data = fresh
        }
    }
    guard let d = data, let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
          var rates = o["rates"] as? [String: Double] else { return nil }
    rates["EUR"] = 1
    return (rates, o["date"] as? String ?? "")
}

var rateCache: (rates: [String: Double], date: String)?? = nil
var rateTable: (rates: [String: Double], date: String)? {
    if rateCache == nil { rateCache = .some(loadRates()) }
    return rateCache!
}

/// Currencies the ECB publishes (Frankfurter's source). Static so unit lookups never hit the network.
let ecbCodes: Set<String> = ["AUD", "BGN", "BRL", "CAD", "CHF", "CNY", "CZK", "DKK", "EUR", "GBP", "HKD", "HUF", "IDR", "ILS", "INR",
                             "ISK", "JPY", "KRW", "MXN", "MYR", "NOK", "NZD", "PHP", "PLN", "RON", "SEK", "SGD", "THB", "TRY", "USD", "ZAR"]

func lookupCurrency(_ raw: String) -> String? {
    let s = raw.lowercased().trimmingCharacters(in: .whitespaces)
    if let c = currencySymbols[s] ?? currencyNames[s] { return c }
    let up = s.uppercased()
    return ecbCodes.contains(up) ? up : nil
}

// MARK: - Parsing

let separators = [" in ", " to ", " as ", " into ", " = ", "=", " > ", ">", "→", " -> ", "->"]

func splitTarget(_ s: String) -> (String, String?) {
    let padded = " " + s + " "
    for sep in separators {
        if let r = padded.range(of: sep, options: .backwards) {
            let left = String(padded[..<r.lowerBound]).trimmingCharacters(in: .whitespaces)
            let right = String(padded[r.upperBound...]).trimmingCharacters(in: .whitespaces)
            if !left.isEmpty { return (left, right.isEmpty ? nil : right) }
        }
    }
    return (s, nil)
}

/// "5", "1.5k", "1/2", "1 1/2", "-40", "2,5" → value; returns the rest of the string.
func leadingNumber(_ s: String) -> (Double, String)? {
    let re = try! NSRegularExpression(pattern: #"^\s*(-?(?:\d+\s+)?\d*[.,]?\d+(?:[.,]\d{3})*(?:[.,]\d+)?(?:\s*/\s*\d+)?(?:e-?\d+)?)\s*(k(?![a-z]))?"#, options: .caseInsensitive)
    let ns = s as NSString
    guard let m = re.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) else { return nil }
    let numText = ns.substring(with: m.range(at: 1)).replacingOccurrences(of: " ", with: " ")
    var value: Double?
    if numText.contains("/") {
        let parts = numText.split(separator: "/").map { $0.trimmingCharacters(in: .whitespaces) }
        let wholeAndNum = parts[0].split(separator: " ")
        if let den = Double(parts[1]), den != 0 {
            if wholeAndNum.count == 2, let w = Double(wholeAndNum[0]), let n = Double(wholeAndNum[1]) { value = w + n / den }
            else if let n = parseNumber(parts[0]) { value = n / den }
        }
    } else { value = parseNumber(numText.replacingOccurrences(of: " ", with: "")) }
    guard var v = value else { return nil }
    if m.range(at: 2).location != NSNotFound { v *= 1000 }
    return (v, ns.substring(from: m.range.location + m.range.length).trimmingCharacters(in: .whitespaces))
}

// MARK: - Output

func unitResult(_ value: Double, _ from: UnitDef, _ to: UnitDef) -> Item {
    let v = Measurement(value: value, unit: from.dim).converted(to: to.dim).value
    let digits = abs(v) >= 100 ? 2 : 4
    var shown = "\(fmt(v, digits: digits)) \(to.name)"
    if to.dim == UnitLength.feet, abs(v) < 100 {
        // Heights read better as feet and inches: 5′ 10.9″
        let totalIn = abs(v) * 12, ft = Int(totalIn / 12), inch = totalIn - Double(ft) * 12
        shown += "  (\(v < 0 ? "−" : "")\(ft)′ \(fmt(inch, digits: 1))″)"
    }
    let iconFile = from.category == "Temperature" ? "temp.png" : from.category == "Data" ? "data.png" : from.category == "Time" ? "time.png" : "unit.png"
    return Item(uid: "\(from.name)>\(to.name)", title: shown, subtitle: "\(fmt(value)) \(from.name) = \(shown) · \(from.category)",
                arg: plain(v, digits: digits + 2), icon: icon(iconFile), text: ItemText(copy: plain(v, digits: digits + 2), largetype: shown),
                mods: ["cmd": Mod(subtitle: "Copy “\(shown)”", arg: shown)])
}

func currencyResult(_ value: Double, _ from: String, _ to: String, _ rates: [String: Double], _ date: String) -> Item? {
    guard let rf = rates[from], let rt = rates[to] else { return nil }
    let v = value / rf * rt
    let shown = "\(fmt(v, digits: 2)) \(to)"
    return Item(uid: "\(from)>\(to)", title: shown, subtitle: "\(fmt(value, digits: 2)) \(from) = \(shown) · 1 \(from) = \(fmt(rt / rf, digits: 4)) \(to) · ECB \(date)",
                arg: plain(v, digits: 2), icon: icon("money.png"), text: ItemText(copy: plain(v, digits: 2), largetype: shown),
                mods: ["cmd": Mod(subtitle: "Copy “\(shown)”", arg: shown)])
}

let examples = ["5 km in mi", "180 cm in ft", "72 kg lb", "100 f", "1.5 l in cups", "120 km/h mph", "4 gb in mb", "250 kcal kj", "$20 to eur", "1000 czk"]

if query.isEmpty {
    output(examples.map { Item(title: $0, subtitle: "Example · Tab to use", valid: false, icon: icon("hint.png"), autocomplete: $0) })
    exit(0)
}

var q = query
var symbolCurrency: String?
// Currency symbol before the number: $20, €5, £3, kč 100
for (sym, code) in currencySymbols where sym.count <= 2 && !sym.allSatisfy({ $0.isLetter }) {
    if q.lowercased().hasPrefix(sym) { symbolCurrency = code; q = String(q.dropFirst(sym.count)); break }
}

let (left, target) = splitTarget(q)
guard let (value, fromText0) = leadingNumber(left) else {
    output([message("Start with a number", "e.g. “5 km in mi”, “100 f”, “$20 to eur” · clear the query for examples", icon: "hint.png")])
    exit(0)
}
var fromText = fromText0
var toText = target
// "5 km mi" — two units without a separator
if toText == nil, lookupUnit(fromText) == nil, lookupCurrency(fromText) == nil {
    // Try every space as the split point: "fl oz ml", "usd eur, gbp".
    for sp in fromText.indices where fromText[sp] == " " {
        let a = String(fromText[..<sp]), b = String(fromText[fromText.index(after: sp)...]).trimmingCharacters(in: .whitespaces)
        let firstB = String(b.split(whereSeparator: { $0 == "," || $0 == " " }).first ?? "")
        if (lookupUnit(a) != nil && lookupUnit(b.split(separator: ",").first.map(String.init) ?? b) != nil)
            || (lookupCurrency(a) != nil && lookupCurrency(firstB) != nil) { fromText = a; toText = b; break }
    }
}

let defaultCurrencies = (config("currencies") ?? "EUR,USD,CZK,GBP").uppercased().split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }

if let fromCur = symbolCurrency ?? (fromText.isEmpty ? nil : lookupCurrency(fromText)) {
    guard let (rates, date) = rateTable else {
        output([message("Couldn't load exchange rates", "Check your connection and try again", icon: "warning.png")]); exit(0)
    }
    var targets: [String]
    if let t = toText {
        let codes = t.split(whereSeparator: { $0 == "," || $0 == " " }).compactMap { lookupCurrency(String($0)) }
        targets = codes
        if targets.isEmpty { output([message("Unknown currency “\(t)”", "Use ISO codes like EUR, USD, CZK, GBP, CHF, PLN", icon: "warning.png")]); exit(0) }
    } else {
        targets = defaultCurrencies.filter { $0 != fromCur }
    }
    let items = targets.compactMap { currencyResult(value, fromCur, $0, rates, date) }
    output(items.isEmpty ? [message("No rate for \(fromCur)", "ECB publishes ~30 currencies", icon: "warning.png")] : items, skipKnowledge: true)
    exit(0)
}

guard let from = lookupUnit(fromText) else {
    output([message(fromText.isEmpty ? "Add a unit after the number" : "Unknown unit “\(fromText)”", "e.g. km, mi, kg, lb, °C, °F, l, cup, gb, km/h, kcal, or a currency like EUR", icon: "hint.png")])
    exit(0)
}

var items: [Item] = []
if let t = toText {
    let targets = t.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
    for tt in targets {
        guard let to = lookupUnit(tt) else { items.append(message("Unknown unit “\(tt)”", "", icon: "warning.png")); continue }
        guard to.category == from.category else {
            items.append(message("Can't convert \(from.category.lowercased()) to \(to.category.lowercased())", "\(from.name) → \(to.name)", icon: "warning.png")); continue
        }
        items.append(unitResult(value, from, to))
    }
} else {
    for alias in popular[from.category] ?? [] {
        if let to = unitIndex[alias], to.dim != from.dim { items.append(unitResult(value, from, to)) }
    }
}
output(items, skipKnowledge: true)
