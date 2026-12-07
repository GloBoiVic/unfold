import Foundation

// Research prototype for issue #50. Not used by the app.

/// Periods a question names, such as "in 2022", "spring 2023" or "August 2022",
/// read without any model. Search ranks entries recorded in those periods
/// first, but only when the journal has recordings there: "summer 2019" in a
/// journal that starts in 2022 is about an event, not a recording date.
enum DateScope {
    static func periods(in text: String, calendar: Calendar) -> [DateInterval] {
        let pattern = /(?i)\b(?:(january|february|march|april|may|june|july|august|september|october|november|december|spring|summer|autumn|fall|winter)\s+(?:of\s+)?)?((?:19|20)\d\d)\b/
        return text.matches(of: pattern).compactMap { match in
            guard let year = Int(match.output.2) else { return nil }
            let (firstMonth, months) = span(of: match.output.1.map { $0.lowercased() })
            guard let start = calendar.date(from: DateComponents(year: year, month: firstMonth, day: 1)),
                  let end = calendar.date(byAdding: .month, value: months, to: start)
            else { return nil }
            return DateInterval(start: start, end: end)
        }
    }

    /// First month and number of months. Seasons are the northern meteorological ones.
    private static func span(of word: String?) -> (Int, Int) {
        switch word {
        case nil: (1, 12)
        case "spring": (3, 3)
        case "summer": (6, 3)
        case "autumn", "fall": (9, 3)
        case "winter": (12, 3)
        case let month?: (months.firstIndex(of: month).map { $0 + 1 } ?? 1, 1)
        }
    }

    private static let months = [
        "january", "february", "march", "april", "may", "june",
        "july", "august", "september", "october", "november", "december",
    ]
}
