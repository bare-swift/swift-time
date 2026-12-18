// SPDX-License-Identifier: Apache-2.0

import Testing
@testable import Time

private func cal(
    _ y: Int, _ mo: Int, _ d: Int, _ h: Int = 0, _ mi: Int = 0, _ s: Int = 0,
    ns: Int = 0, off: Int? = 0
) -> Calendar {
    Calendar(year: y, month: mo, day: d, hour: h, minute: mi, second: s, nanosecond: ns, offsetSeconds: off)
}

/// Ported from the `time` crate 0.3.41, `tests/parsing.rs` (`iso_8601`,
/// `iso_8601_error`).
@Suite("ISO8601.parse (time upstream)")
struct ISO8601ParseUpstreamTests {
    static let cases: [(String, Calendar)] = [
        ("2021-01-02T03:04:05Z", cal(2021, 1, 2, 3, 4, 5)),
        ("2021-002T03:04:05Z", cal(2021, 1, 2, 3, 4, 5)),
        ("2021-W01-2T03:04:05Z", cal(2021, 1, 5, 3, 4, 5)),
        ("-002021-01-02T03:04:05+01:00", cal(-2021, 1, 2, 3, 4, 5, off: 3_600)),
        ("20210102T03.1Z", cal(2021, 1, 2, 3, 6, 0)),
        ("2021002T0304.1Z", cal(2021, 1, 2, 3, 4, 6)),
        ("2021W012T030405.1-0100", cal(2021, 1, 5, 3, 4, 5, ns: 100_000_000, off: -3_600)),
        ("20210102T03Z", cal(2021, 1, 2, 3, 0, 0)),
        ("20210102T0304Z", cal(2021, 1, 2, 3, 4, 0)),
        ("2022-07-22T12:52:50.349409", cal(2022, 7, 22, 12, 52, 50, ns: 349_409_000, off: nil)),
    ]

    @Test("iso_8601", arguments: cases)
    func parse(_ c: (String, Calendar)) throws {
        #expect(try ISO8601.parse(c.0) == c.1)
    }

    @Test("iso_8601_error", arguments: [
        "20210102T03:04Z", "20210102T03.", "2021-0102", "2021-01-x", "2021-Wx",
        "2021-W012", "2021-W01-x", "2021-01-02T03:x", "2021-01-02T03:04x",
        "2021-01-02T03:04:", "01:02",
    ])
    func parseError(_ s: String) {
        #expect(throws: TimeError.self) { try ISO8601.parse(s) }
    }
}

/// Ported from the `time` crate 0.3.41, `tests/formatting.rs` (`iso_8601`,
/// `iso_8601_issue_678`).
@Suite("ISO8601.format (time upstream)")
struct ISO8601FormatUpstreamTests {
    typealias O = ISO8601.Options
    static let base = cal(2021, 1, 2, 3, 4, 5)

    static let configs: [(O, String)] = [
        (O(), "2021-01-02T03:04:05.000000000Z"),
        (O(useSeparators: false), "20210102T030405.000000000Z"),
        (O(sixDigitYear: true), "+002021-01-02T03:04:05.000000000Z"),
        (O(timePrecision: .hour(decimalDigits: 0)), "2021-01-02T03Z"),
        (O(timePrecision: .minute(decimalDigits: 0)), "2021-01-02T03:04Z"),
        (O(timePrecision: .second(decimalDigits: 0)), "2021-01-02T03:04:05Z"),
        (O(dateKind: .ordinal), "2021-002T03:04:05.000000000Z"),
        (O(dateKind: .week), "2020-W53-6T03:04:05.000000000Z"),
    ]

    @Test("assert_format_config", arguments: configs)
    func config(_ c: (O, String)) throws {
        #expect(try ISO8601.format(Self.base, options: c.0) == c.1)
    }

    @Test("expanded years")
    func expandedYears() throws {
        let c = cal(-123_456, 1, 2, 3, 4, 5)
        #expect(try ISO8601.format(c, options: O(sixDigitYear: true)) == "-123456-01-02T03:04:05.000000000Z")
        #expect(try ISO8601.format(c, options: O(sixDigitYear: true, dateKind: .ordinal)) == "-123456-002T03:04:05.000000000Z")
        #expect(try ISO8601.format(c, options: O(sixDigitYear: true, dateKind: .week)) == "-123456-W01-4T03:04:05.000000000Z")
    }

    @Test("offsets")
    func offsets() throws {
        let c = cal(2021, 1, 2, 3, 4, 5, off: 3_600)
        #expect(try ISO8601.format(c) == "2021-01-02T03:04:05.000000000+01:00")
        #expect(try ISO8601.format(c, options: O(offsetPrecision: .hour)) == "2021-01-02T03:04:05.000000000+01")
    }

    @Test("format errors")
    func errors() throws {
        #expect(throws: TimeError.outOfRange(field: "year")) {
            try ISO8601.format(cal(10_000, 1, 1))
        }
        #expect(throws: TimeError.outOfRange(field: "year")) {
            // 10000-W01-1 is 10000-01-03.
            try ISO8601.format(cal(10_000, 1, 3), options: O(dateKind: .week))
        }
        #expect(throws: TimeError.outOfRange(field: "year")) {
            try ISO8601.format(cal(10_000, 1, 1), options: O(dateKind: .ordinal))
        }
        #expect(throws: TimeError.outOfRange(field: "offsetSeconds")) {
            try ISO8601.format(cal(2021, 1, 2, 3, 4, 5, off: 1))
        }
        #expect(throws: TimeError.outOfRange(field: "offsetMinute")) {
            try ISO8601.format(cal(2021, 1, 2, 3, 4, 5, off: 60), options: O(offsetPrecision: .hour))
        }
    }

    @Test("iso_8601_issue_678: fractions are truncated", arguments: [
        (9, "2021-01-02T03:04:05.999999999Z"),
        (6, "2021-01-02T03:04:05.999999Z"),
        (3, "2021-01-02T03:04:05.999Z"),
    ])
    func issue678(_ c: (Int, String)) throws {
        let v = cal(2021, 1, 2, 3, 4, 5, ns: 999_999_999)
        #expect(try ISO8601.format(v, options: O(timePrecision: .second(decimalDigits: c.0))) == c.1)
    }
}

@Suite("ISO8601 (bare-swift)")
struct ISO8601LocalTests {
    @Test("hour and minute fractions format exactly")
    func fractions() throws {
        let c = cal(2021, 1, 2, 3, 30, 0)
        #expect(try ISO8601.format(c, options: .init(timePrecision: .hour(decimalDigits: 1))) == "2021-01-02T03.5Z")
        let d = cal(2021, 1, 2, 3, 4, 30)
        #expect(try ISO8601.format(d, options: .init(timePrecision: .minute(decimalDigits: 2))) == "2021-01-02T03:04.50Z")
    }

    @Test("date-only and local forms")
    func components() throws {
        let c = cal(2021, 1, 2, 3, 4, 5, off: nil)
        #expect(try ISO8601.format(c, options: .init(components: .date)) == "2021-01-02")
        #expect(try ISO8601.format(c, options: .init(components: .dateTime, timePrecision: .second(decimalDigits: 0))) == "2021-01-02T03:04:05")
        #expect(throws: TimeError.outOfRange(field: "offsetSeconds")) { try ISO8601.format(c) }
        #expect(try ISO8601.parse("2021-01-02") == cal(2021, 1, 2, off: nil))
    }

    @Test("week 53 only exists in long years")
    func week53() throws {
        #expect(try ISO8601.parse("2020-W53-6") == cal(2021, 1, 2, off: nil))
        #expect(throws: TimeError.outOfRange(field: "week")) { try ISO8601.parse("2021-W53-1") }
    }

    @Test("ordinal 366 only in leap years")
    func ordinal366() throws {
        #expect(try ISO8601.parse("2020-366") == cal(2020, 12, 31, off: nil))
        #expect(throws: TimeError.outOfRange(field: "ordinal")) { try ISO8601.parse("2021-366") }
    }

    @Test("comma decimal sign")
    func comma() throws {
        #expect(try ISO8601.parse("2021-01-02T03:04:05,5Z") == cal(2021, 1, 2, 3, 4, 5, ns: 500_000_000))
    }

    @Test("RFC 3339 strings parse the same way")
    func rfc3339Subset() throws {
        for s in ["2026-05-10T07:30:00Z", "2026-05-10T07:30:00.123456789+05:30", "1985-04-12T23:20:50.52-04:00"] {
            #expect(try ISO8601.parse(s) == RFC3339.parse(s))
        }
    }

    @Test("format → parse round-trips every date kind", arguments: [
        ISO8601.Options.DateKind.calendar, .week, .ordinal,
    ])
    func roundTrip(_ kind: ISO8601.Options.DateKind) throws {
        var day = Calendar.daysFromCivil(year: 1999, month: 12, day: 20)
        let end = Calendar.daysFromCivil(year: 2030, month: 1, day: 10)
        while day <= end {
            let (y, m, d) = Calendar.civilFromDays(day)
            let c = cal(y, m, d, 13, 14, 15, ns: 123_000_000, off: -18_000)
            for sep in [true, false] {
                let s = try ISO8601.format(c, options: .init(useSeparators: sep, dateKind: kind))
                #expect(try ISO8601.parse(s) == c, "\(s)")
            }
            day += 1
        }
    }

    @Test("ISO week dates")
    func isoWeek() throws {
        // From the time crate's `Date::iso_week` doc examples.
        #expect(cal(2019, 1, 1).isoWeekDate.week == 1)
        #expect(cal(2019, 10, 4).isoWeekDate.week == 40)
        #expect(cal(2020, 1, 1).isoWeekDate.week == 1)
        #expect(cal(2020, 12, 31).isoWeekDate.week == 53)
        #expect(cal(2021, 1, 1).isoWeekDate.week == 53)
        #expect(cal(2021, 1, 1).isoWeekDate.year == 2020)
        #expect(cal(2019, 1, 1).isoWeekday == 2)
        #expect(cal(2019, 9, 1).isoWeekday == 7)
        #expect(Calendar.isoWeeksInYear(2020) == 53)
        #expect(Calendar.isoWeeksInYear(2021) == 52)
    }
}
