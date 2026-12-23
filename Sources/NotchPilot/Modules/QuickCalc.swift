import Foundation

/// Type-as-you-think maths and conversions: "20% of 899", "sqrt(2)*3", "5 km to mi", "72 f in c", "100 usd to inr".
/// Pure logic with no app dependencies, so it can be tested on its own.
enum QuickCalc {
    struct Answer: Equatable {
        var value: Double
        var text: String
        /// Set when the answer needs exchange rates that have not been loaded yet.
        var needsRates = false
    }

    static func evaluate(_ input: String, rates: [String: Double] = [:]) -> Answer? {
        let s = normalize(input)
        guard s.rangeOfCharacter(from: .alphanumerics) != nil else { return nil }
        if let c = conversion(s, rates: rates) { return c }
        // A lone number is not a question.
        if Double(s) != nil { return nil }
        guard let v = number(s) else { return nil }
        return Answer(value: v, text: format(v))
    }

    // MARK: clean-up

    private static func normalize(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        while s.hasSuffix("=") || s.hasSuffix("?") { s = String(s.dropLast()).trimmingCharacters(in: .whitespaces) }
        for (a, b) in [("×", "*"), ("·", "*"), ("÷", "/"), ("−", "-"), ("–", "-"), ("**", "^"), ("π", " pi "), ("√", " sqrt "),
                       ("→", " to "), ("->", " to "), ("=>", " to "), ("²", "^2"), ("³", "^3")] {
            s = s.replacingOccurrences(of: a, with: b)
        }
        // "₹500" and "$500" become "500 inr" and "500 usd".
        for (sym, code) in [("₹", "inr"), ("$", "usd"), ("€", "eur"), ("£", "gbp"), ("¥", "jpy")] {
            s = s.replacingOccurrences(of: "\\\(sym)\\s*([0-9][0-9.,]*)", with: "$1 \(code)", options: .regularExpression)
            s = s.replacingOccurrences(of: sym, with: " \(code) ")
        }
        // Thousands separators, including Indian grouping (1,00,000).
        s = s.replacingOccurrences(of: "(?<=[0-9]),(?=[0-9])", with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        return s.trimmingCharacters(in: .whitespaces)
    }

    // MARK: numbers

    static func format(_ v: Double, decimals: Int = 6) -> String {
        guard v.isFinite else { return v.isNaN ? "Not a number" : (v > 0 ? "∞" : "-∞") }
        let v = v == 0 ? 0 : v
        let a = abs(v)
        if a != 0, a >= 1e15 || a < 1e-6 { return String(format: "%.6g", v) }
        let f = NumberFormatter()
        f.locale = Locale(identifier: "en_US")
        f.numberStyle = .decimal
        f.maximumFractionDigits = a >= 1000 ? min(decimals, 4) : decimals
        return f.string(from: NSNumber(value: v)) ?? String(v)
    }

    // MARK: expression parser

    private enum Tok: Equatable { case num(Double), id(String), op(Character) }

    /// A value that remembers it was written as a percentage, so "200 + 15%" means 230.
    private struct Val { var v: Double; var percent = false; var plain: Double { percent ? v / 100 : v } }

    static func number(_ s: String) -> Double? {
        guard let toks = tokenize(s), !toks.isEmpty else { return nil }
        var p = Parser(t: toks)
        guard let v = p.expr(), p.i == toks.count else { return nil }
        return v.plain
    }

    private static func tokenize(_ s: String) -> [Tok]? {
        var out: [Tok] = []
        let c = Array(s)
        var i = 0
        while i < c.count {
            let ch = c[i]
            if ch == " " { i += 1; continue }
            if ch.isNumber || ch == "." {
                var j = i
                while j < c.count, c[j].isNumber || c[j] == "." { j += 1 }
                // Scientific notation: 1e5, 2.5e-3
                if j < c.count, c[j] == "e" {
                    var k = j + 1
                    if k < c.count, c[k] == "-" || c[k] == "+" { k += 1 }
                    if k < c.count, c[k].isNumber {
                        while k < c.count, c[k].isNumber { k += 1 }
                        j = k
                    }
                }
                guard let v = Double(String(c[i..<j])) else { return nil }
                out.append(.num(v)); i = j; continue
            }
            if ch.isLetter {
                var j = i
                while j < c.count, c[j].isLetter || (c[j].isNumber && j > i) { j += 1 }
                out.append(.id(String(c[i..<j]))); i = j; continue
            }
            guard "+-*/^%()!".contains(ch) else { return nil }
            out.append(.op(ch)); i += 1
        }
        return out
    }

    private struct Parser {
        var t: [Tok]
        var i = 0
        var peek: Tok? { i < t.count ? t[i] : nil }
        mutating func eat(_ o: Character) -> Bool { if peek == .op(o) { i += 1; return true }; return false }
        mutating func word(_ w: String) -> Bool { if peek == .id(w) { i += 1; return true }; return false }

        mutating func expr() -> Val? {
            guard var a = term() else { return nil }
            while true {
                let plus: Bool
                if eat("+") || word("plus") { plus = true } else if eat("-") || word("minus") { plus = false } else { return a }
                guard let b = term() else { return nil }
                if b.percent && !a.percent { a = Val(v: a.v * (1 + (plus ? 1 : -1) * b.v / 100)) }
                else if b.percent && a.percent { a = Val(v: a.v + (plus ? b.v : -b.v), percent: true) }
                else { a = Val(v: a.plain + (plus ? b.v : -b.v)) }
            }
        }

        mutating func term() -> Val? {
            guard var a = unary() else { return nil }
            while true {
                if eat("*") || word("of") || word("times") || word("x") {
                    guard let b = unary() else { return nil }
                    a = Val(v: a.plain * b.plain)
                } else if eat("/") || word("over") || word("by") {
                    guard let b = unary() else { return nil }
                    a = Val(v: a.plain / b.plain)
                } else if word("mod") {
                    guard let b = unary() else { return nil }
                    a = Val(v: a.plain.truncatingRemainder(dividingBy: b.plain))
                } else if word("off") {
                    // "15% off 2400"
                    guard let b = unary() else { return nil }
                    a = Val(v: b.plain * (1 - a.v / 100))
                } else if startsPrimary() {
                    // 2pi, 3(4+5), 2 sqrt 9
                    guard let b = unary() else { return nil }
                    a = Val(v: a.plain * b.plain)
                } else { return a }
            }
        }

        private func startsPrimary() -> Bool {
            switch peek {
            case .op("("): return true
            case .id(let w): return QuickCalc.functions[w] != nil || QuickCalc.constants[w] != nil
            default: return false
            }
        }

        mutating func unary() -> Val? {
            if eat("-") { return unary().map { Val(v: -$0.v, percent: $0.percent) } }
            if eat("+") { return unary() }
            guard let a = postfix() else { return nil }
            if eat("^") {
                guard let b = unary() else { return nil }
                return Val(v: pow(a.plain, b.plain))
            }
            return a
        }

        mutating func postfix() -> Val? {
            guard var a = primary() else { return nil }
            while true {
                if eat("!") {
                    guard a.plain >= 0, a.plain <= 170, a.plain == a.plain.rounded() else { return nil }
                    a = Val(v: a.plain < 2 ? 1 : (2...Int(a.plain)).reduce(1.0) { $0 * Double($1) })
                } else if peek == .op("%") {
                    // "17 % 5" is a remainder; "17%" on its own is a percentage.
                    if i + 1 < t.count, case .num = t[i + 1] {
                        i += 1
                        guard let b = primary() else { return nil }
                        a = Val(v: a.plain.truncatingRemainder(dividingBy: b.plain))
                    } else { i += 1; a = Val(v: a.v, percent: true) }
                } else if word("percent") { a = Val(v: a.v, percent: true)
                } else { return a }
            }
        }

        mutating func primary() -> Val? {
            switch peek {
            case .num(let v): i += 1; return Val(v: v)
            case .op("("):
                i += 1
                guard let v = expr() else { return nil }
                // A missing closing bracket at the very end is fine while typing.
                if !eat(")") && i != t.count { return nil }
                return v
            case .id(let w):
                i += 1
                if let k = QuickCalc.constants[w] { return Val(v: k) }
                guard let f = QuickCalc.functions[w], let a = postfixArgument() else { return nil }
                return Val(v: f(a.plain))
            default: return nil
            }
        }

        private mutating func postfixArgument() -> Val? {
            if peek == .op("-") { i += 1; return postfixArgument().map { Val(v: -$0.plain) } }
            return primary()
        }
    }

    private static let constants: [String: Double] = ["pi": .pi, "e": M_E, "tau": 2 * .pi, "phi": 1.618033988749895]

    private static let functions: [String: (Double) -> Double] = [
        "sqrt": { $0.squareRoot() }, "root": { $0.squareRoot() }, "cbrt": { cbrt($0) },
        "sin": { tidy(sin($0 * .pi / 180)) }, "cos": { tidy(cos($0 * .pi / 180)) }, "tan": { tidy(tan($0 * .pi / 180)) },
        "asin": { asin($0) * 180 / .pi }, "acos": { acos($0) * 180 / .pi }, "atan": { atan($0) * 180 / .pi },
        "ln": { log($0) }, "log": { log10($0) }, "log2": { log2($0) }, "exp": { exp($0) },
        "abs": { abs($0) }, "round": { $0.rounded() }, "floor": { floor($0) }, "ceil": { ceil($0) },
    ]

    private static func tidy(_ v: Double) -> Double { abs(v) < 1e-12 ? 0 : v }

    // MARK: units

    private struct Unit { var kind: String; var factor: Double; var label: String }

    private static let units: [String: Unit] = {
        var u: [String: Unit] = [:]
        func add(_ kind: String, _ factor: Double, _ label: String, _ names: String...) {
            for n in names + [label.lowercased()] { u[n] = Unit(kind: kind, factor: factor, label: label) }
        }
        add("length", 1, "m", "metre", "metres", "meter", "meters")
        add("length", 1000, "km", "kms", "kilometre", "kilometres", "kilometer", "kilometers")
        add("length", 0.01, "cm", "centimetre", "centimetres", "centimeter", "centimeters")
        add("length", 0.001, "mm", "millimetre", "millimetres", "millimeter", "millimeters")
        add("length", 1609.344, "mi", "mile", "miles")
        add("length", 0.9144, "yd", "yard", "yards")
        add("length", 0.3048, "ft", "foot", "feet")
        add("length", 0.0254, "in", "inch", "inches")
        add("length", 1852, "nmi")
        add("mass", 1, "kg", "kgs", "kilo", "kilos", "kilogram", "kilograms")
        add("mass", 0.001, "g", "gm", "gms", "gram", "grams")
        add("mass", 1e-6, "mg", "milligram", "milligrams")
        add("mass", 1000, "t", "ton", "tons", "tonne", "tonnes")
        add("mass", 0.45359237, "lb", "lbs", "pound", "pounds")
        add("mass", 0.028349523125, "oz", "ounce", "ounces")
        add("mass", 6.35029318, "st", "stone")
        add("volume", 1, "L", "liter", "liters", "litre", "litres")
        add("volume", 0.001, "ml", "millilitre", "millilitres", "milliliter", "milliliters")
        add("volume", 3.785411784, "gal", "gallon", "gallons")
        add("volume", 0.946352946, "qt", "quart", "quarts")
        add("volume", 0.473176473, "pt", "pint", "pints")
        add("volume", 0.2365882365, "cups", "cup")
        add("volume", 0.0295735295625, "fl oz", "floz")
        add("volume", 0.01478676478125, "tbsp", "tablespoon", "tablespoons")
        add("volume", 0.00492892159375, "tsp", "teaspoon", "teaspoons")
        add("area", 1, "m²", "m^2", "sqm", "sq m")
        add("area", 1e6, "km²", "km^2", "sq km")
        add("area", 0.09290304, "sq ft", "ft^2", "sqft")
        add("area", 4046.8564224, "acres", "acre")
        add("area", 10000, "ha", "hectare", "hectares")
        add("speed", 1 / 3.6, "km/h", "kmh", "kph", "kmph")
        add("speed", 0.44704, "mph")
        add("speed", 1, "m/s", "mps")
        add("speed", 0.514444, "knots", "knot", "kn")
        add("time", 1, "s", "sec", "secs", "second", "seconds")
        add("time", 0.001, "ms", "millisecond", "milliseconds")
        add("time", 60, "min", "mins", "minute", "minutes")
        add("time", 3600, "h", "hr", "hrs", "hour", "hours")
        add("time", 86400, "days", "day", "d")
        add("time", 604800, "weeks", "week", "wk")
        add("time", 2629746, "months", "month")
        add("time", 31556952, "years", "year", "yr", "yrs")
        add("data", 1, "bytes", "byte", "b")
        add("data", 1e3, "KB"); add("data", 1e6, "MB"); add("data", 1e9, "GB"); add("data", 1e12, "TB"); add("data", 1e15, "PB")
        add("data", 1024, "KiB"); add("data", 1_048_576, "MiB"); add("data", 1_073_741_824, "GiB"); add("data", 1_099_511_627_776, "TiB")
        add("data", 0.125, "bits", "bit"); add("data", 125_000, "Mbit", "megabit", "megabits"); add("data", 125_000_000, "Gbit")
        add("energy", 1, "J", "joule", "joules"); add("energy", 1000, "kJ"); add("energy", 4.184, "cal"); add("energy", 4184, "kcal")
        add("energy", 3_600_000, "kWh"); add("energy", 3600, "Wh")
        add("pressure", 1, "Pa"); add("pressure", 1000, "kPa"); add("pressure", 100_000, "bar"); add("pressure", 6894.757, "psi"); add("pressure", 101_325, "atm")
        add("temp", 0, "°C", "c", "celsius"); add("temp", 1, "°F", "f", "fahrenheit"); add("temp", 2, "K", "kelvin")
        return u
    }()

    private static let currencyNames = ["rupee": "inr", "rupees": "inr", "rs": "inr", "dollar": "usd", "dollars": "usd",
                                        "euro": "eur", "euros": "eur", "yen": "jpy", "yuan": "cny", "rmb": "cny"]
    private static let currencies: Set<String> = ["aud", "brl", "cad", "chf", "cny", "czk", "dkk", "eur", "gbp", "hkd", "huf", "idr", "ils",
                                                  "inr", "isk", "jpy", "krw", "mxn", "myr", "nok", "nzd", "php", "pln", "ron", "sek", "sgd",
                                                  "thb", "try", "usd", "zar"]

    private static func currency(_ s: String) -> String? {
        let k = currencyNames[s] ?? s
        return currencies.contains(k) ? k.uppercased() : nil
    }

    private static func conversion(_ s: String, rates: [String: Double]) -> Answer? {
        for word in [" to ", " in ", " into ", " as "] {
            // Use the last occurrence, so "5 in to cm" splits at "to".
            guard let r = s.range(of: word, options: .backwards) else { continue }
            let left = String(s[..<r.lowerBound]).trimmingCharacters(in: .whitespaces)
            let to = String(s[r.upperBound...]).trimmingCharacters(in: .whitespaces)
            guard let (amount, from) = split(left) else { continue }

            if let a = currency(from), let b = currency(to) {
                if a == b { return Answer(value: amount, text: "\(format(amount, decimals: 2)) \(b)") }
                guard let ra = rates[a], let rb = rates[b], ra > 0 else { return Answer(value: .nan, text: "", needsRates: true) }
                let v = amount / ra * rb
                return Answer(value: v, text: "\(format(v, decimals: 2)) \(b)")
            }
            guard let a = units[from], let b = units[to], a.kind == b.kind else { continue }
            let v = a.kind == "temp" ? temperature(amount, a.factor, b.factor) : amount * a.factor / b.factor
            return Answer(value: v, text: "\(format(v, decimals: 4)) \(b.label)")
        }
        return nil
    }

    /// "2+3 km" → (5, "km"). The unit is the longest known name at the end.
    private static func split(_ s: String) -> (Double, String)? {
        let words = s.split(separator: " ").map(String.init)
        for take in [2, 1] where words.count > take {
            let unit = words.suffix(take).joined(separator: " ")
            if units[unit] != nil || currency(unit) != nil, let v = number(words.dropLast(take).joined(separator: " ")) { return (v, unit) }
        }
        // "5km", "72f"
        guard let r = s.range(of: "[a-z°/]+(\\^2)?$", options: .regularExpression), r.lowerBound > s.startIndex else {
            return nil
        }
        let unit = String(s[r])
        guard units[unit] != nil || currency(unit) != nil, let v = number(String(s[..<r.lowerBound])) else { return nil }
        return (v, unit)
    }

    private static func temperature(_ v: Double, _ from: Double, _ to: Double) -> Double {
        let c = from == 0 ? v : (from == 1 ? (v - 32) * 5 / 9 : v - 273.15)
        return to == 0 ? c : (to == 1 ? c * 9 / 5 + 32 : c + 273.15)
    }
}
