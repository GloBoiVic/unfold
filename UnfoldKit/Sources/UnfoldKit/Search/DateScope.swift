import Foundation

/// Periods a question names, read without any model: "in 2022", "spring 2023",
/// "between March and June 2023", "since 2024", "last summer", "two years ago",
/// "in May". Search moves entries recorded in those periods up and says so;
/// it never hides other entries. A period with no recordings is ignored,
/// because then it's about an event, not a recording date.
///
/// Deliberately unsupported (no period is returned): spelled-out years
/// ("twenty twenty-three"), decades ("the 2020s"), vague spans ("recently",
/// "a couple of years ago"), seasons without a year or "this"/"last"
/// ("in the summer", which is often generic), and periods defined by events
/// ("the year Nan died"). A specific day is widened to its month.
nonisolated public enum DateScope {
    public enum Kind: String, Sendable {
        /// Names a calendar period: "spring 2023", "2022 to 2024".
        case explicit
        /// Counts from today: "last summer", "two years ago".
        case relative
        /// Leaves out the year, so the most recent one is assumed: "in May".
        case inferred
    }

    public struct Period: Equatable, Sendable {
        public let interval: DateInterval
        /// The words it was read from, to show the person what was understood.
        public let phrase: String
        public let kind: Kind
    }

    public static func periods(in text: String, now: Date, calendar: Calendar) -> [Period] {
        let lower = text.lowercased()
        var taken: [Range<String.Index>] = []
        var found: [(Range<String.Index>, Period)] = []
        func accept(_ range: Range<String.Index>, _ interval: DateInterval?, _ kind: Kind) {
            guard let interval, !taken.contains(where: { $0.overlaps(range) }) else { return }
            taken.append(range)
            found.append((range, Period(interval: interval, phrase: String(lower[range]), kind: kind)))
        }
        let c = Parts(calendar: calendar, now: now)

        // Ranges first, so their parts aren't read as separate periods.
        for m in lower.matches(of: /\b(?:from|between)\s+((?:19|20)\d\d)\s+(?:to|and|until)\s+((?:19|20)\d\d)\b/) {
            accept(m.range, c.span(from: c.year(m.output.1), to: c.year(m.output.2)), .explicit)
        }
        for m in lower.matches(of: /\b((?:19|20)\d\d)\s*(?:-|–|—)\s*((?:19|20)\d\d)\b/) {
            accept(m.range, c.span(from: c.year(m.output.1), to: c.year(m.output.2)), .explicit)
        }
        for m in lower.matches(of: /\b(?:from|between)\s+([a-z]+)\s+((?:19|20)\d\d)\s+(?:to|and|until)\s+([a-z]+)\s+((?:19|20)\d\d)\b/) {
            accept(m.range, c.span(from: c.month(m.output.1, Int(m.output.2)), to: c.month(m.output.3, Int(m.output.4))), .explicit)
        }
        for m in lower.matches(of: /\b(?:from|between)\s+([a-z]+)\s+(?:to|and|until)\s+([a-z]+)\s+((?:19|20)\d\d)\b/) {
            guard let year = Int(m.output.3), let first = Parts.monthNumber(m.output.1), let last = Parts.monthNumber(m.output.2) else { continue }
            accept(m.range, c.span(from: c.month(m.output.1, first > last ? year - 1 : year), to: c.month(m.output.2, year)), .explicit)
        }
        // Open ranges.
        for m in lower.matches(of: /\b(since|after|before)\s+(?:([a-z]+)\s+)?((?:19|20)\d\d)\b/) {
            let named = m.output.2.flatMap { Parts.monthNumber($0) != nil ? c.month($0, Int(m.output.3)) : nil }
            guard let period = named ?? c.year(m.output.3) else { continue }
            let interval: DateInterval? = switch m.output.1 {
            case "since": period.start < now ? DateInterval(start: period.start, end: now) : nil
            case "after": period.end < now ? DateInterval(start: period.end, end: now) : nil
            default: DateInterval(start: .distantPast, end: period.start)
            }
            accept(m.range, interval, .explicit)
        }
        // Relative to today.
        for m in lower.matches(of: /\b(this|last|past)\s+([a-z]+)\b/) {
            accept(m.range, c.relative(String(m.output.1), String(m.output.2)), .relative)
        }
        for m in lower.matches(of: /\b(a|an|one|two|three|four|five|six|seven|eight|nine|ten|\d{1,2})\s+(year|month)s?\s+ago\b/) {
            guard let n = Parts.count(m.output.1) else { continue }
            let unit: Calendar.Component = m.output.2 == "year" ? .year : .month
            accept(m.range, calendar.date(byAdding: unit, value: -n, to: now).flatMap { calendar.dateInterval(of: unit, for: $0) }, .relative)
        }
        // A year, maybe with a month, season or part of the year before it.
        for m in lower.matches(of: /\b(?:(early|mid|late)\s+)?(?:(?:the\s+)?([a-z]+)\s+(?:of\s+)?)?((?:19|20)\d\d)\b/) {
            let part = m.output.1.map(String.init)
            let word = m.output.2.map(String.init)
            if let word, Parts.monthNumber(word[...]) != nil || Parts.season(word) != nil {
                accept(m.range, Parts.monthNumber(word[...]) != nil ? c.month(word[...], Int(m.output.3)) : c.season(word, Int(m.output.3)), .explicit)
            } else if let year = c.year(m.output.3) {
                // Skip a word before the year that isn't a month or season ("in 2023").
                let start = word == nil ? m.range.lowerBound : lower.range(of: String(m.output.3), range: m.range)!.lowerBound
                let range = part != nil && word == nil ? m.range : start..<m.range.upperBound
                accept(range, part.flatMap { c.part($0, of: year) } ?? year, .explicit)
            }
        }
        // A month without a year, only after "in" or "during", so "May I…" isn't a date.
        for m in lower.matches(of: /\b(?:in|during)\s+([a-z]+)\b/) {
            guard Parts.monthNumber(m.output.1) != nil else { continue }
            accept(m.range, c.mostRecent(month: Parts.monthNumber(m.output.1)!), .inferred)
        }
        return found.sorted { $0.0.lowerBound < $1.0.lowerBound }.map(\.1)
    }

    /// Calendar arithmetic for the parser.
    private nonisolated struct Parts {
        let calendar: Calendar
        let now: Date

        static let months = ["january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november", "december"]

        static func monthNumber(_ word: Substring) -> Int? {
            if let index = months.firstIndex(of: String(word)) { return index + 1 }
            if word.count >= 3, word != "may", let index = months.firstIndex(where: { $0.hasPrefix(word) && word.count == 3 }) { return index + 1 }
            return nil
        }

        /// First month of the season (northern meteorological seasons).
        static func season(_ word: String) -> Int? {
            switch word {
            case "spring": 3
            case "summer": 6
            case "autumn", "fall": 9
            case "winter": 12
            default: nil
            }
        }

        static func count(_ word: Substring) -> Int? {
            let words = ["a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10]
            return words[String(word)] ?? Int(word)
        }

        func interval(year: Int, month: Int, months: Int) -> DateInterval? {
            guard let start = calendar.date(from: DateComponents(year: year, month: month, day: 1)),
                  let end = calendar.date(byAdding: .month, value: months, to: start) else { return nil }
            return DateInterval(start: start, end: end)
        }

        func year(_ text: Substring) -> DateInterval? { Int(text).flatMap { interval(year: $0, month: 1, months: 12) } }

        func month(_ word: Substring, _ year: Int?) -> DateInterval? {
            guard let year, let month = Self.monthNumber(word) else { return nil }
            return interval(year: year, month: month, months: 1)
        }

        /// "winter 2023" is December 2023 to February 2024.
        func season(_ word: String, _ year: Int?) -> DateInterval? {
            guard let year, let first = Self.season(word) else { return nil }
            return interval(year: year, month: first, months: 3)
        }

        func part(_ word: String, of year: DateInterval) -> DateInterval? {
            let y = calendar.component(.year, from: year.start)
            return switch word {
            case "early": interval(year: y, month: 1, months: 4)
            case "mid": interval(year: y, month: 5, months: 4)
            default: interval(year: y, month: 9, months: 4)
            }
        }

        func span(from first: DateInterval?, to last: DateInterval?) -> DateInterval? {
            guard let first, let last, first.start < last.end else { return nil }
            return DateInterval(start: first.start, end: last.end)
        }

        /// The most recent occurrence of the month that has begun by today.
        func mostRecent(month: Int) -> DateInterval? {
            let year = calendar.component(.year, from: now)
            let thisYear = interval(year: year, month: month, months: 1)
            if let thisYear, thisYear.start <= now { return thisYear }
            return interval(year: year - 1, month: month, months: 1)
        }

        func relative(_ which: String, _ unit: String) -> DateInterval? {
            let year = calendar.component(.year, from: now)
            switch (which, unit) {
            case ("this", "year"): return interval(year: year, month: 1, months: 12)
            case ("last", "year"): return interval(year: year - 1, month: 1, months: 12)
            case ("past", "year"): return calendar.date(byAdding: .year, value: -1, to: now).map { DateInterval(start: $0, end: now) }
            case ("this", "month"): return calendar.dateInterval(of: .month, for: now)
            case ("last", "month"): return calendar.date(byAdding: .month, value: -1, to: now).flatMap { calendar.dateInterval(of: .month, for: $0) }
            case ("this", "week"): return calendar.dateInterval(of: .weekOfYear, for: now)
            case ("last", "week"): return calendar.date(byAdding: .weekOfYear, value: -1, to: now).flatMap { calendar.dateInterval(of: .weekOfYear, for: $0) }
            default: break
            }
            if let first = Self.season(unit) {
                // Seasons that start in each candidate year, newest first.
                let candidates = [year + 1, year, year - 1, year - 2].compactMap { interval(year: $0, month: first, months: 3) }
                if which == "this" {
                    return candidates.first { $0.contains(now) } ?? interval(year: first == 12 && calendar.component(.month, from: now) <= 2 ? year - 1 : year, month: first, months: 3)
                }
                if which == "last" { return candidates.first { $0.end <= now } }
            }
            if let month = Self.monthNumber(unit[...]) {
                if which == "this" { return interval(year: year, month: month, months: 1) }
                if which == "last" {
                    let thisYear = interval(year: year, month: month, months: 1)
                    if let thisYear, thisYear.end <= now { return thisYear }
                    return interval(year: year - 1, month: month, months: 1)
                }
            }
            return nil
        }
    }
}
