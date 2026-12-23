import Foundation

/// Finds the date in a line someone typed: "Call Mom at 5pm", "Dentist Friday 4pm", "Tea in 20 min".
enum QuickDate {
    struct Hit: Equatable {
        /// The line without the date words.
        var title: String
        var date: Date
    }

    static func parse(_ line: String, now: Date = Date(), calendar: Calendar = .current) -> Hit? {
        let text = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        return relative(text, now) ?? detected(text, now, calendar)
    }

    private static let relativePattern = try! NSRegularExpression(
        pattern: #"\bin\s+(an?|half\s+an|\d+(?:\.\d+)?)\s*(minutes?|mins?|m|hours?|hrs?|h|days?|weeks?)\b"#, options: .caseInsensitive)

    /// "in 20 min", "in an hour", "in half an hour", "in 2 days"
    private static func relative(_ text: String, _ now: Date) -> Hit? {
        let ns = text as NSString
        guard let m = relativePattern.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { return nil }
        let amount = ns.substring(with: m.range(at: 1)).lowercased()
        let unit = ns.substring(with: m.range(at: 2)).lowercased()
        let n = amount.hasPrefix("half") ? 0.5 : (Double(amount) ?? 1)
        let seconds: Double = unit.hasPrefix("m") ? 60 : unit.hasPrefix("h") ? 3600 : unit.hasPrefix("d") ? 86_400 : 604_800
        guard n > 0, n * seconds < 400 * 86_400 else { return nil }
        return Hit(title: strip(ns, m.range), date: now.addingTimeInterval(n * seconds))
    }

    private static let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue)

    private static func detected(_ text: String, _ now: Date, _ calendar: Calendar) -> Hit? {
        let ns = text as NSString
        guard let m = detector?.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)), var date = m.date else { return nil }
        let words = ns.substring(with: m.range).lowercased()
        // A bare number is part of the sentence ("buy 12 eggs"), not a time.
        guard words.rangeOfCharacter(from: .letters) != nil || words.contains(":") || words.contains("/") else { return nil }
        // The detector counts from the real clock; "5pm" after five means tomorrow.
        if date <= now {
            let late = now.timeIntervalSince(date)
            guard late < 86_400, let next = calendar.date(byAdding: .day, value: 1, to: date) else { return nil }
            date = next
        }
        return Hit(title: strip(ns, m.range), date: date)
    }

    /// Cuts the date out and tidies what is left: no dangling "at", double spaces or stray commas.
    private static func strip(_ s: NSString, _ r: NSRange) -> String {
        var head = s.substring(to: r.location), tail = s.substring(from: r.location + r.length)
        head = head.replacingOccurrences(of: #"[\s,;:–-]*\b(at|on|by|for|from|this|next)?\s*$"#, with: "", options: [.regularExpression, .caseInsensitive])
        tail = tail.replacingOccurrences(of: #"^[\s,;:–-]+"#, with: "", options: .regularExpression)
        let joined = [head, tail].filter { !$0.isEmpty }.joined(separator: " ")
        let clean = joined.replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: " ,;:-–\n\t"))
        return clean.prefix(1).uppercased() + clean.dropFirst()
    }

    /// "Today 5:00 PM", "Tomorrow 9:00 AM", "Fri 4:00 PM", "12 Jan"
    static func short(_ d: Date, now: Date = Date(), calendar c: Calendar = .current) -> String {
        var time = d.formatted(date: .omitted, time: .shortened)
        // 5 PM rather than 5:00 PM. Clocks without AM and PM keep their zeros.
        if c.component(.minute, from: d) == 0, time.contains(where: \.isLetter) { time = time.replacingOccurrences(of: ":00", with: "") }
        if c.isDate(d, inSameDayAs: now) { return time }
        if let t = c.date(byAdding: .day, value: 1, to: now), c.isDate(d, inSameDayAs: t) { return "Tomorrow \(time)" }
        if d > now, d.timeIntervalSince(now) < 6 * 86_400 { return "\(d.formatted(.dateTime.weekday(.abbreviated))) \(time)" }
        return d.formatted(.dateTime.day().month(.abbreviated))
    }
}
