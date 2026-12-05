// SPDX-License-Identifier: LicenseRef-tokenstat-source-available
import Foundation

enum InsightDayAxis {
    private static let wireFormat = Date.ISO8601FormatStyle(timeZone: .gmt)
        .year().month().day().dateSeparator(.dash)

    private static let parser: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.isLenient = false
        return formatter
    }()

    static func position(_ key: String) -> Double? {
        guard let date = date(for: key) else { return nil }
        return floor(date.timeIntervalSince1970 / 86_400)
    }

    static func domain(_ keys: [String]) -> ClosedRange<Double> {
        let days = keys.compactMap(position)
        guard let first = days.min(), let last = days.max() else { return 0...1 }
        return (first - 0.5)...(last + 0.5)
    }

    static func title(_ key: String) -> String {
        guard let date = date(for: key) else { return key }
        var style = Date.FormatStyle(date: .abbreviated, time: .omitted)
        style.timeZone = TimeZone(secondsFromGMT: 0)!
        return date.formatted(style)
    }

    private static func date(for key: String) -> Date? {
        // ISO parsing can normalize impossible dates. A round trip keeps the
        // fast path strict and leaves historic and noncanonical keys to the
        // Gregorian formatter that originally handled them.
        if key.utf8.count == 10, key >= "1582-10-15",
           let date = try? wireFormat.parse(key), wireFormat.format(date) == key {
            return date
        }
        return parser.date(from: key)
    }

    static func tokenCount(_ value: Double) -> UInt64 {
        guard !value.isNaN, value > 0 else { return 0 }
        guard value < Double(UInt64.max) else { return .max }
        return UInt64(value)
    }
}
