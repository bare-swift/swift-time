// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

import Testing
@testable import Time

/// Ported from `humantime` 2.2.0 `src/duration.rs` (`mod test`).
@Suite("HumanDuration (humantime upstream)")
struct HumanDurationUpstreamTests {
    static func d(_ secs: Int64, _ nanos: Int64) -> Duration {
        Duration(nanoseconds: secs * 1_000_000_000 + nanos)
    }

    static let units: [(String, Int64, Int64)] = [
        ("17nsec", 0, 17), ("17nanos", 0, 17), ("33ns", 0, 33),
        ("3usec", 0, 3_000), ("78us", 0, 78_000),
        ("31msec", 0, 31_000_000), ("31millis", 0, 31_000_000), ("6ms", 0, 6_000_000),
        ("3000s", 3_000, 0), ("300sec", 300, 0), ("300secs", 300, 0),
        ("50seconds", 50, 0), ("1second", 1, 0),
        ("100m", 6_000, 0), ("12min", 720, 0), ("12mins", 720, 0),
        ("1minute", 60, 0), ("7minutes", 420, 0),
        ("2h", 7_200, 0), ("7hr", 25_200, 0), ("7hrs", 25_200, 0),
        ("1hour", 3_600, 0), ("24hours", 86_400, 0),
        ("1day", 86_400, 0), ("2days", 172_800, 0), ("365d", 31_536_000, 0),
        ("1week", 604_800, 0), ("7weeks", 4_233_600, 0), ("52w", 31_449_600, 0),
        ("1month", 2_630_016, 0), ("3months", 3 * 2_630_016, 0), ("12M", 31_560_192, 0),
        ("1year", 31_557_600, 0), ("7years", 7 * 31_557_600, 0), ("17y", 536_479_200, 0),
    ]

    @Test("test_units", arguments: units)
    func testUnits(_ c: (String, Int64, Int64)) throws {
        #expect(try HumanDuration.parse(c.0) == Self.d(c.1, c.2))
    }

    @Test("test_combo")
    func testCombo() throws {
        #expect(try HumanDuration.parse("20 min 17 nsec ") == Self.d(1_200, 17))
        #expect(try HumanDuration.parse("2h 15m") == Self.d(8_100, 0))
    }

    @Test("all_86400_seconds")
    func all86400Seconds() throws {
        for second in Int64(0)..<86_400 {
            let d = Self.d(second, 0)
            #expect(try HumanDuration.parse(HumanDuration.format(d)) == d)
        }
    }

    /// Upstream draws 10 000 random values below 253 370 764 800 s with
    /// `rand`. ``Duration`` tops out near 9.22e9 s, so this draws from a
    /// fixed SplitMix64 stream below that bound (see EXCEPTIONS.md).
    static let maxSeconds: UInt64 = UInt64(Int64.max) / 1_000_000_000 - 1

    struct SplitMix64 {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }

    @Test("random_second")
    func randomSecond() throws {
        var rng = SplitMix64(state: 1)
        for _ in 0..<10_000 {
            let d = Self.d(Int64(rng.next() % Self.maxSeconds), 0)
            #expect(try HumanDuration.parse(HumanDuration.format(d)) == d)
        }
    }

    @Test("random_any")
    func randomAny() throws {
        var rng = SplitMix64(state: 2)
        for _ in 0..<10_000 {
            let d = Self.d(Int64(rng.next() % Self.maxSeconds), Int64(rng.next() % 1_000_000_000))
            #expect(try HumanDuration.parse(HumanDuration.format(d)) == d)
        }
    }

    @Test("test_overlow", arguments: [
        "100000000000000000000ns", "100000000000000000us", "100000000000000ms",
        "100000000000000000000s", "10000000000000000000m", "1000000000000000000h",
        "100000000000000000d", "10000000000000000w", "1000000000000000M", "10000000000000y",
    ])
    func testOverflow(_ s: String) {
        #expect(throws: TimeError.numberOverflow) { try HumanDuration.parse(s) }
    }

    @Test("test_nice_error_message")
    func niceErrors() {
        #expect(throws: TimeError.unknownUnit("", value: 123, start: 3, end: 3)) {
            try HumanDuration.parse("123")
        }
        #expect(throws: TimeError.unknownUnit("", value: 1, start: 11, end: 11)) {
            try HumanDuration.parse("10 months 1")
        }
        #expect(throws: TimeError.unknownUnit("nights", value: 10, start: 2, end: 8)) {
            try HumanDuration.parse("10nights")
        }
    }

    @Test("test_error_cases")
    func errorCases() {
        #expect(throws: TimeError.numberExpected(atOffset: 0)) { try HumanDuration.parse("\0") }
        #expect(throws: TimeError.empty) { try HumanDuration.parse("\r") }
        #expect(throws: TimeError.invalidCharacter(atOffset: 1)) { try HumanDuration.parse("1~") }
        #expect(throws: TimeError.invalidCharacter(atOffset: 2)) { try HumanDuration.parse("1Nå") }
        #expect(throws: TimeError.unknownUnit("nanosmsec", value: 221, start: 10, end: 19)) {
            try HumanDuration.parse("222nsec221nanosmsec7s5msec572s")
        }
    }

    @Test("doc examples")
    func docExamples() throws {
        #expect(try HumanDuration.parse("2h 37min") == Self.d(9_420, 0))
        #expect(try HumanDuration.parse("32ms") == Self.d(0, 32_000_000))
        #expect(HumanDuration.format(Self.d(9_420, 0)) == "2h 37m")
        #expect(HumanDuration.format(Self.d(0, 32_000_000)) == "32ms")
    }
}

@Suite("HumanDuration (bare-swift)")
struct HumanDurationLocalTests {
    @Test("zero formats as 0s")
    func zero() throws {
        #expect(HumanDuration.format(.zero) == "0s")
        #expect(try HumanDuration.parse("0s") == .zero)
    }

    @Test("long components pluralise")
    func plurals() throws {
        let d = Duration.seconds(31_557_600 + 2 * 2_630_016 + 86_400 + 3_661)
        #expect(HumanDuration.format(d) == "1year 2months 1day 1h 1m 1s")
        #expect(try HumanDuration.parse(HumanDuration.format(d)) == d)
    }

    @Test("sub-second components")
    func subSecond() {
        #expect(HumanDuration.format(.nanoseconds(1_002_003_004)) == "1s 2ms 3us 4ns")
    }

    @Test("negative durations format with a leading minus")
    func negative() {
        #expect(HumanDuration.format(-.minutes(90)) == "-1h 30m")
        #expect(HumanDuration.format(Duration(nanoseconds: .min)).hasPrefix("-292years"))
    }

    @Test("spans can run together")
    func runTogether() throws {
        #expect(try HumanDuration.parse("1h30m") == .minutes(90))
    }

    @Test("Duration range limit")
    func rangeLimit() throws {
        #expect(try HumanDuration.parse("292y") == .seconds(292 * 31_557_600))
        #expect(throws: TimeError.numberOverflow) { try HumanDuration.parse("293y") }
    }

    @Test("leading number expected after whitespace")
    func numberExpectedOffset() {
        // Like humantime, the offset is where the scan for a number began.
        #expect(throws: TimeError.numberExpected(atOffset: 3)) { try HumanDuration.parse("1h  m") }
    }
}
