import Foundation

/// The dates the person chose to search in, shown as a chip above the
/// results. Only the person sets it: dates in a question never change it,
/// they only move matches from that period up.
public enum SearchScope: Hashable, Sendable {
    case allTime
    case thisYear
    case last12Months
    case year(Int)
    /// From the start of the first day to the end of the last, as the person chose them.
    case dates(from: Date, to: Date)

    /// The interval searched; nil searches everything.
    public func interval(now: Date = .now, calendar: Calendar = .current) -> DateInterval? {
        switch self {
        case .allTime:
            return nil
        case .thisYear:
            return calendar.dateInterval(of: .year, for: now)
        case .last12Months:
            guard let start = calendar.date(byAdding: .year, value: -1, to: now) else { return nil }
            return DateInterval(start: start, end: now)
        case .year(let year):
            guard let start = calendar.date(from: DateComponents(year: year, month: 1, day: 1)) else { return nil }
            return calendar.dateInterval(of: .year, for: start)
        case .dates(let from, let to):
            let first = calendar.startOfDay(for: min(from, to))
            let lastDay = calendar.startOfDay(for: max(from, to))
            guard let end = calendar.date(byAdding: .day, value: 1, to: lastDay) else { return nil }
            return DateInterval(start: first, end: end.addingTimeInterval(-0.001))
        }
    }

    /// "All time", "This year", "2023", "3 Mar – 9 Jun 2023".
    public func title(calendar: Calendar = .current) -> String {
        switch self {
        case .allTime: "All time"
        case .thisYear: "This year"
        case .last12Months: "Last 12 months"
        case .year(let year): String(year)
        case .dates(let from, let to):
            (min(from, to)..<max(from, to)).formatted(.interval.day().month(.abbreviated).year())
        }
    }

    public var isAllTime: Bool { self == .allTime }

    /// The scopes offered for a journal with entries recorded on `dates`:
    /// all time, this year, the last 12 months, then each earlier year with
    /// entries, newest first. Choosing dates is offered separately.
    public static func choices(for dates: [Date], now: Date = .now, calendar: Calendar = .current) -> [SearchScope] {
        let thisYear = calendar.component(.year, from: now)
        let years = Set(dates.map { calendar.component(.year, from: $0) }).filter { $0 < thisYear }
        return [.allTime, .thisYear, .last12Months] + years.sorted(by: >).map(SearchScope.year)
    }

    /// How many of `dates` the scope includes, for the scope sheet.
    public func count(of dates: [Date], now: Date = .now, calendar: Calendar = .current) -> Int {
        guard let interval = interval(now: now, calendar: calendar) else { return dates.count }
        return dates.count { interval.contains($0) }
    }
}
