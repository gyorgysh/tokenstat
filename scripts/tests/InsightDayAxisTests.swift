// SPDX-License-Identifier: LicenseRef-tokenstat-source-available
// Compile with InsightDayAxis.swift.
import Foundation
@main struct InsightDayAxisTests {
    static func main() {
        precondition(InsightDayAxis.position("2026-09-04")! - InsightDayAxis.position("2026-09-01")! == 3)
        precondition(InsightDayAxis.position("2024-03-01")! - InsightDayAxis.position("2024-02-28")! == 2)
        precondition(InsightDayAxis.position("2000-02-29")! - InsightDayAxis.position("2000-02-28")! == 1)
        precondition(InsightDayAxis.position("1900-02-29") == nil)
        precondition(InsightDayAxis.position("2026-02-30") == nil)
        precondition(InsightDayAxis.position("2026-04-31") == nil)
        precondition(InsightDayAxis.position("2026-2-03") == InsightDayAxis.position("2026-02-03"))
        precondition(InsightDayAxis.position("1970-01-01") == 0)
        precondition(InsightDayAxis.position("1969-12-31") == -1)
        precondition(InsightDayAxis.position("1582-10-15")! - InsightDayAxis.position("1582-10-04")! == 1)
        precondition(InsightDayAxis.position("not a day") == nil)
        let domain = InsightDayAxis.domain(["2026-09-01", "2026-09-04"])
        precondition(domain.upperBound - domain.lowerBound == 4)
        precondition(InsightDayAxis.domain(["2026-09-04", "unavailable", "2026-09-01"]) == domain)
        precondition(InsightDayAxis.title("2026-2-03") == InsightDayAxis.title("2026-02-03"))
        precondition(InsightDayAxis.title("2026-02-30") == "2026-02-30")
        precondition(InsightDayAxis.domain([]) == 0...1)
        precondition(InsightDayAxis.tokenCount(1.9) == 1)
        precondition(InsightDayAxis.tokenCount(-1) == 0)
        precondition(InsightDayAxis.tokenCount(.nan) == 0)
        precondition(InsightDayAxis.tokenCount(.infinity) == .max)
        precondition(InsightDayAxis.tokenCount(Double(UInt64.max)) == .max)
        precondition(InsightDayAxis.tokenCount(Double(UInt64.max).nextUp) == .max)
        precondition(InsightDayAxis.tokenCount(Double(UInt64.max).nextDown) < .max)
        print("PASS: daily chart gaps, leap days, invalid dates and large token ticks")
    }
}
