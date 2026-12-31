import Foundation

enum TradingSession: Equatable, Sendable {
    /// Kept for API compatibility; never emitted by `MarketHoursService.currentSession`.
    case preMarket
    case regular
    /// Kept for API compatibility; never emitted by `MarketHoursService.currentSession`.
    case postMarket
    case closed

    /// Live quotes / auto-refresh only during the regular session (RTH).
    /// Pre-market and post-market are treated as closed for product purposes.
    var isQuotable: Bool {
        self == .regular
    }
}

protocol MarketHoursServiceProtocol: Sendable {
    func currentSession(at date: Date) -> TradingSession
    func isQuotable(at date: Date) -> Bool
    func isMarketOpen(at date: Date) -> Bool
    func nextOpenDate(from date: Date) -> Date?
    func lastMarketClose(from date: Date) -> Date?
    /// Regular-session close for the Eastern calendar day of `day` (16:00 ET, or early close).
    /// Returns `nil` when `day` is not a trading day.
    func regularCloseDate(on day: Date) -> Date?
}

extension MarketHoursServiceProtocol {
    func currentSession() -> TradingSession {
        currentSession(at: .now)
    }

    func isQuotable() -> Bool {
        isQuotable(at: .now)
    }

    func isMarketOpen() -> Bool {
        isMarketOpen(at: .now)
    }

    func nextOpenDate() -> Date? {
        nextOpenDate(from: .now)
    }

    /// Use the observation time in session and the most recent close otherwise.
    func quoteDate(at date: Date) -> Date? {
        isQuotable(at: date) ? date : lastMarketClose(from: date)
    }

    /// Exclude the next Eastern midnight, even across weekends and holidays.
    func quoteDay(at date: Date) -> Range<Date>? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = EasternTimeZone.americaNewYork
        guard let reference = quoteDate(at: date),
              let day = calendar.dateInterval(of: .day, for: reference) else { return nil }
        return day.start..<day.end
    }

    func lastMarketClose() -> Date? {
        lastMarketClose(from: .now)
    }

    /// Default 16:00 ET close for mocks/stubs that do not model early closes.
    func regularCloseDate(on day: Date) -> Date? {
        var calendar = Calendar(identifier: .gregorian)
        let timeZone = EasternTimeZone.americaNewYork
        calendar.timeZone = timeZone
        var components = calendar.dateComponents([.year, .month, .day], from: day)
        components.hour = 16
        components.minute = 0
        components.second = 0
        components.timeZone = timeZone
        return calendar.date(from: components)
    }
}

/// US equity market hours limited to **regular trading hours (RTH)** only.
///
/// Quotable / live prices / auto-refresh apply only 9:30–16:00 ET (or early close).
/// Pre-market (4:00–9:30) and post-market (close–20:00) are treated as closed —
/// same as overnight for product purposes.
struct MarketHoursService: MarketHoursServiceProtocol {
    private enum SessionMinutes {
        static let regularOpen = 9 * 60 + 30
        /// Standard regular-session close (4:00 PM ET).
        static let regularClose = 16 * 60
        /// Typical NYSE early close (1:00 PM ET).
        static let earlyClose = 13 * 60
    }

    /// NYSE early-close days → regular-session end as minutes since midnight ET.
    /// Covers the same years as the full-holiday set (2026–2028). Extend annually.
    /// Source: NYSE Holidays & Trading Hours (day after Thanksgiving, Christmas Eve when applicable).
    private static let earlyCloses: [String: Int] = [
        "2026-11-27": SessionMinutes.earlyClose, // day after Thanksgiving
        "2026-12-24": SessionMinutes.earlyClose, // Christmas Eve
        "2027-11-26": SessionMinutes.earlyClose, // day after Thanksgiving
        // 2027-12-24 is a full holiday (Christmas observed); no Christmas Eve early close in 2027.
        "2028-07-03": SessionMinutes.earlyClose, // day before Independence Day
        "2028-11-24": SessionMinutes.earlyClose, // day after Thanksgiving
    ]

    private let calendar: Calendar
    private let timeZone: TimeZone

    /// Last calendar year covered by `fullHolidays` / `earlyCloses`. Extend before year-end.
    static let holidayTableThroughYear = 2028

    /// True when the embedded holiday table covers `year` (and callers should extend before it expires).
    static func holidayTableCovers(year: Int) -> Bool {
        year <= holidayTableThroughYear
    }

    /// Highest calendar year present in embedded holiday / early-close keys.
    /// Keep equal to `holidayTableThroughYear` when extending the tables.
    static func holidayTableMaxKeyYear() -> Int {
        let holidayYears = fullHolidays.compactMap { Int($0.prefix(4)) }
        let earlyYears = earlyCloses.keys.compactMap { Int($0.prefix(4)) }
        return (holidayYears + earlyYears).max() ?? 0
    }

    init(
        calendar: Calendar = Calendar(identifier: .gregorian),
        timeZone: TimeZone = EasternTimeZone.americaNewYork
    ) {
        var configured = calendar
        configured.timeZone = timeZone
        self.calendar = configured
        self.timeZone = timeZone
    }

    /// Returns `.regular` only during RTH; `.closed` otherwise (including pre/post).
    /// Does not emit `.preMarket` / `.postMarket` — those cases remain on the enum for API compatibility only.
    func currentSession(at date: Date = .now) -> TradingSession {
        guard isTradingDay(date) else { return .closed }

        let minutes = minutesSinceMidnight(on: date)
        let regularClose = regularCloseMinutes(on: date)

        if minutes >= SessionMinutes.regularOpen, minutes < regularClose {
            return .regular
        }
        return .closed
    }

    func isQuotable(at date: Date = .now) -> Bool {
        currentSession(at: date).isQuotable
    }

    func isMarketOpen(at date: Date = .now) -> Bool {
        currentSession(at: date) == .regular
    }

    /// Next regular open (9:30 ET) on a trading day. `nil` when already in a quotable (RTH) session.
    func nextOpenDate(from date: Date = .now) -> Date? {
        if isQuotable(at: date) { return nil }

        if let open = regularOpen(on: date), date < open {
            return open
        }

        var day = calendar.startOfDay(for: date)

        for _ in 0..<10 {
            guard let nextDay = calendar.date(byAdding: .day, value: 1, to: day) else {
                return nil
            }
            day = nextDay

            if let open = regularOpen(on: day) {
                return open
            }
        }

        return nil
    }

    /// Most recent regular-session close (16:00 ET, or early close when applicable).
    func lastMarketClose(from date: Date) -> Date? {
        var day = calendar.startOfDay(for: date)

        if let close = marketCloseIfTradingDay(on: day), date >= close {
            return close
        }

        for _ in 0..<10 {
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else {
                return nil
            }
            day = previous
            if let close = marketCloseIfTradingDay(on: day) {
                return close
            }
        }

        return nil
    }

    /// Regular-session close for the Eastern calendar day of `day` (16:00 ET, or early close).
    /// Returns `nil` when `day` is not a trading day.
    func regularCloseDate(on day: Date) -> Date? {
        marketCloseIfTradingDay(on: day)
    }

    private func isTradingDay(_ date: Date) -> Bool {
        let weekday = calendar.component(.weekday, from: date)
        guard weekday != 1, weekday != 7 else { return false }
        return !isHoliday(date)
    }

    private func minutesSinceMidnight(on date: Date) -> Int {
        let hour = calendar.component(.hour, from: date)
        let minute = calendar.component(.minute, from: date)
        return hour * 60 + minute
    }

    /// Regular-session end in minutes since midnight ET (early close when applicable).
    private func regularCloseMinutes(on date: Date) -> Int {
        Self.earlyCloses[dayKey(for: date)] ?? SessionMinutes.regularClose
    }

    private func regularOpen(on day: Date) -> Date? {
        guard isTradingDay(day) else { return nil }

        var components = calendar.dateComponents([.year, .month, .day], from: day)
        components.hour = 9
        components.minute = 30
        components.second = 0
        components.timeZone = timeZone

        return calendar.date(from: components)
    }

    private func marketCloseIfTradingDay(on day: Date) -> Date? {
        guard isTradingDay(day) else { return nil }

        let closeMinutes = regularCloseMinutes(on: day)
        var components = calendar.dateComponents([.year, .month, .day], from: day)
        components.hour = closeMinutes / 60
        components.minute = closeMinutes % 60
        components.second = 0
        components.timeZone = timeZone

        return calendar.date(from: components)
    }

    private func dayKey(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    private func isHoliday(_ date: Date) -> Bool {
        Self.fullHolidays.contains(dayKey(for: date))
    }

    /// NYSE full-holiday set for the years covered by `holidayTableThroughYear`.
    private static let fullHolidays: Set<String> = [
        "2026-01-01", "2026-01-19", "2026-02-16", "2026-04-03",
        "2026-05-25", "2026-06-19", "2026-07-03", "2026-09-07",
        "2026-11-26", "2026-12-25",
        "2027-01-01", "2027-01-18", "2027-02-15", "2027-03-26",
        "2027-05-31", "2027-06-18", "2027-07-05", "2027-09-06",
        "2027-11-25", "2027-12-24", // No Friday observance for Saturday New Year.
        "2028-01-17", "2028-02-21", "2028-04-14", "2028-05-29",
        "2028-06-19", "2028-07-04", "2028-09-04", "2028-11-23",
        "2028-12-25"
    ]
}
