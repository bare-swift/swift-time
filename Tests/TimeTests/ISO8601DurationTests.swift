// SPDX-License-Identifier: Apache-2.0

import Testing
@testable import Time

typealias D = ISO8601Duration

/// Ported from the `iso8601` crate 0.6.2: `tests/lib.rs`
/// (`test_duration_ymdhms`, `test_duration_weeks`) and
/// `src/parsers/tests.rs` (duration cases).
@Suite("ISO8601Duration (iso8601 upstream)")
struct ISO8601DurationUpstreamTests {
    static let cases: [(String, D, Int64?)] = [
        ("P1Y2M3DT4H5M6S", D(years: 1, months: 2, days: 3, hours: 4, minutes: 5, seconds: 6), 36_993_906_000_000_000),
        ("P1Y2M3DT4H5M6.7S", D(years: 1, months: 2, days: 3, hours: 4, minutes: 5, seconds: 6, nanoseconds: 700_000_000), 36_993_906_700_000_000),
        ("P1Y2M3DT4H5M6,7S", D(years: 1, months: 2, days: 3, hours: 4, minutes: 5, seconds: 6, nanoseconds: 700_000_000), 36_993_906_700_000_000),
        ("P1Y2MT4H5M", D(years: 1, months: 2, hours: 4, minutes: 5), 36_734_700_000_000_000),
        ("P1Y", D(years: 1), 31_536_000_000_000_000),
        ("PT4H", D(hours: 4), 14_400_000_000_000),
        ("PT6.7S", D(seconds: 6, nanoseconds: 700_000_000), 6_700_000_000),
        ("PT6,700S", D(seconds: 6, nanoseconds: 700_000_000), 6_700_000_000),
        ("P0Y", D(), 0),
        ("PT0S", D(), 0),
        ("PT42M30S", D(minutes: 42, seconds: 30), 2_550_000_000_000),
        ("P0001-02-03T04:05:06", D(years: 1, months: 2, days: 3, hours: 4, minutes: 5, seconds: 6), 36_993_906_000_000_000),
        // 63 652 348 800 s is beyond `Duration`'s range (see EXCEPTIONS.md).
        ("P2018-04-27T00:00:00", D(years: 2018, months: 4, days: 27), nil),
        ("P0W", D(), 0),
        ("P26W", D(weeks: 26), 15_724_800_000_000_000),
        ("P52W", D(weeks: 52), 31_449_600_000_000_000),
        ("PT30S", D(seconds: 30), nil),
        ("PT30.123S", D(seconds: 30, nanoseconds: 123_000_000), nil),
        ("P2021Y11M16DT23H26M59.123S", D(years: 2021, months: 11, days: 16, hours: 23, minutes: 26, seconds: 59, nanoseconds: 123_000_000), nil),
        ("P2021Y11M16DT23H26M59S", D(years: 2021, months: 11, days: 16, hours: 23, minutes: 26, seconds: 59), nil),
        ("P2021Y11M16DT23H26M", D(years: 2021, months: 11, days: 16, hours: 23, minutes: 26), nil),
        ("P2021Y11M16DT23H", D(years: 2021, months: 11, days: 16, hours: 23), nil),
        ("P2021Y11M16D", D(years: 2021, months: 11, days: 16), nil),
        ("P2021Y11M16DT1S", D(years: 2021, months: 11, days: 16, seconds: 1), nil),
        ("P2021Y11M16DT0.471S", D(years: 2021, months: 11, days: 16, nanoseconds: 471_000_000), nil),
        ("P2021Y11M", D(years: 2021, months: 11), nil),
        ("P11M", D(months: 11), nil),
        ("P16D", D(days: 16), nil),
        ("P0D", D(), nil),
        ("PT12H", D(hours: 12), nil),
        ("PT8760H", D(hours: 8_760), nil),
        ("PT15M", D(minutes: 15), nil),
        ("PT600M", D(minutes: 600), nil),
        ("PT16S", D(seconds: 16), nil),
        ("PT900S", D(seconds: 900), nil),
        ("P365D", D(days: 365), nil),
        ("P36500D", D(days: 36_500), nil),
    ]

    @Test("parse", arguments: cases)
    func parse(_ c: (String, D, Int64?)) throws {
        let d = try D.parse(c.0)
        #expect(d == c.1)
        if let ns = c.2 {
            #expect(try d.toDuration() == Duration(nanoseconds: ns))
        }
    }

    @Test("toDuration overflow")
    func overflow() throws {
        #expect(throws: TimeError.numberOverflow) { try D.parse("P2018-04-27T00:00:00").toDuration() }
    }

    @Test("errors", arguments: [
        "", "P", "1Y2M3DT4H5M6S", "T4H5M6S", "P1", "PW", "0001-02-03T04:05:06",
    ])
    func errors(_ s: String) {
        #expect(throws: TimeError.self) { try D.parse(s) }
    }

    @Test("display re-parses (display.rs tests)")
    func displayReparse() throws {
        for d in [
            D(years: 2021, months: 11, days: 16, hours: 23, minutes: 26, seconds: 59, nanoseconds: 123_000_000),
            D(weeks: 4), D(), D(seconds: 1, nanoseconds: 5_000_000),
        ] {
            #expect(try D.parse(d.description) == d)
        }
    }
}

@Suite("ISO8601Duration (bare-swift)")
struct ISO8601DurationLocalTests {
    @Test("description")
    func description() {
        #expect(D().description == "P0D")
        #expect(D(weeks: 26).description == "P26W")
        #expect(D(hours: 1, minutes: 30).description == "PT1H30M")
        // The iso8601 crate writes milliseconds unpadded ("1.5S" for 5 ms);
        // this writes the exact fraction.
        #expect(D(seconds: 1, nanoseconds: 5_000_000).description == "PT1.005S")
    }

    @Test("T needs a time component")
    func emptyTime() {
        #expect(throws: TimeError.self) { try D.parse("PT") }
        #expect(throws: TimeError.self) { try D.parse("P1DT") }
    }

    @Test("fraction needs digits")
    func fractionDigits() {
        #expect(throws: TimeError.self) { try D.parse("PT1.S") }
    }

    @Test("weeks can combine with other components")
    func weeksCombined() throws {
        #expect(try D.parse("P1W2D") == D(weeks: 1, days: 2))
        #expect(try D.parse("P1W2D").toDuration() == .seconds(9 * 86_400))
    }

    @Test("component overflow")
    func componentOverflow() {
        #expect(throws: TimeError.numberOverflow) { try D.parse("P99999999999999999999D") }
    }
}
