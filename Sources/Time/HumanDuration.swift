// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
// Copyright (c) 2026 The bare-swift Project Authors.

/// Human-readable durations such as `"1h 30m"` or `"2days 4hours"`.
///
/// A port of the duration half of the Rust `humantime` crate (2.2). The
/// grammar is a sequence of spans, each an unsigned integer followed by a
/// unit. Whitespace between and inside spans is ignored, and spans can
/// also run together (`"1h30m"`).
///
/// | Unit | Spellings | Value |
/// |---|---|---|
/// | nanoseconds | `nanos`, `nsec`, `ns` | 1 ns |
/// | microseconds | `usec`, `us` | 1 µs |
/// | milliseconds | `millis`, `msec`, `ms` | 1 ms |
/// | seconds | `seconds`, `second`, `secs`, `sec`, `s` | 1 s |
/// | minutes | `minutes`, `minute`, `mins`, `min`, `m` | 60 s |
/// | hours | `hours`, `hour`, `hrs`, `hr`, `h` | 3 600 s |
/// | days | `days`, `day`, `d` | 86 400 s |
/// | weeks | `weeks`, `week`, `w` | 7 days |
/// | months | `months`, `month`, `M` | 30.44 days (2 630 016 s) |
/// | years | `years`, `year`, `y` | 365.25 days (31 557 600 s) |
///
/// Units are case-sensitive: `M` is months and `m` is minutes.
///
/// ```swift
/// let d = try HumanDuration.parse("2h 37min")   // 9 420 s
/// HumanDuration.format(d)                       // "2h 37m"
/// ```
///
/// ``Duration`` holds signed `Int64` nanoseconds, so the largest value
/// ``parse(_:)`` accepts is about 292 years. Larger values throw
/// ``TimeError/numberOverflow``.
public enum HumanDuration {
    /// Parses a human-readable duration such as `"1hour 12min 5s"`.
    ///
    /// - Throws: ``TimeError/empty`` for empty or all-whitespace input,
    ///   ``TimeError/numberExpected(atOffset:)`` where a span does not start
    ///   with a digit, ``TimeError/invalidCharacter(atOffset:)`` for a
    ///   character that is neither an ASCII letter, a digit nor whitespace,
    ///   ``TimeError/unknownUnit(_:value:start:end:)`` for a missing or
    ///   unrecognized unit, and ``TimeError/numberOverflow`` when the total
    ///   does not fit in ``Duration``. Offsets are UTF-8 byte offsets into
    ///   the input, matching `humantime`.
    public static func parse(_ s: String) throws(TimeError) -> Duration {
        var parser = HumanDurationParser(s)
        return try parser.parse()
    }

    /// Formats a duration as a human-readable string, such as `"2h 37m"`.
    ///
    /// The output follows `humantime`'s `format_duration`: years, months
    /// and days are spelled out and pluralised (`"1year 2months 3days"`),
    /// smaller units use `h`, `m`, `s`, `ms`, `us` and `ns`, zero
    /// components are skipped, and a zero duration is `"0s"`. For every
    /// non-negative duration, ``parse(_:)`` returns the same value.
    ///
    /// `humantime` has no negative durations. A negative duration is
    /// formatted as its magnitude with a leading `-`, which ``parse(_:)``
    /// does not accept.
    public static func format(_ d: Duration) -> String {
        let negative = d.nanoseconds < 0
        let magnitude = d.nanoseconds.magnitude
        let secs = magnitude / 1_000_000_000
        let nanos = magnitude % 1_000_000_000

        if secs == 0 && nanos == 0 {
            return "0s"
        }

        let years = secs / 31_557_600
        let ydays = secs % 31_557_600
        let months = ydays / 2_630_016
        let mdays = ydays % 2_630_016
        let days = mdays / 86_400
        let daySecs = mdays % 86_400
        let hours = daySecs / 3_600
        let minutes = daySecs % 3_600 / 60
        let seconds = daySecs % 60

        let millis = nanos / 1_000_000
        let micros = nanos / 1_000 % 1_000
        let nanosec = nanos % 1_000

        var out = negative ? "-" : ""
        var started = false
        func item(_ value: UInt64, _ name: String, plural: Bool) {
            guard value > 0 else { return }
            if started { out.append(" ") }
            out.append(String(value))
            out.append(name)
            if plural && value > 1 { out.append("s") }
            started = true
        }
        item(years, "year", plural: true)
        item(months, "month", plural: true)
        item(days, "day", plural: true)
        item(hours, "h", plural: false)
        item(minutes, "m", plural: false)
        item(seconds, "s", plural: false)
        item(millis, "ms", plural: false)
        item(micros, "us", plural: false)
        item(nanosec, "ns", plural: false)
        return out
    }
}

/// Direct translation of `humantime::duration::Parser`. Positions are
/// UTF-8 byte offsets so that error offsets match the Rust crate.
struct HumanDurationParser {
    let source: String
    let scalars: [Unicode.Scalar]
    /// UTF-8 byte offset of each scalar, plus one trailing entry for the end.
    let offsets: [Int]
    var index = 0
    var seconds: UInt64 = 0
    var nanos: UInt64 = 0

    init(_ s: String) {
        source = s
        scalars = Array(s.unicodeScalars)
        var offs: [Int] = []
        offs.reserveCapacity(scalars.count + 1)
        var o = 0
        for sc in scalars {
            offs.append(o)
            o += UTF8.width(sc)
        }
        offs.append(o)
        offsets = offs
    }

    /// Byte offset of the next unread scalar (Rust's `Parser::off`).
    var off: Int { offsets[index] }

    mutating func next() -> Unicode.Scalar? {
        guard index < scalars.count else { return nil }
        defer { index += 1 }
        return scalars[index]
    }

    static func digit(_ c: Unicode.Scalar) -> UInt64? {
        c.value >= 0x30 && c.value <= 0x39 ? UInt64(c.value - 0x30) : nil
    }

    static func isASCIILetter(_ c: Unicode.Scalar) -> Bool {
        (c.value >= 0x41 && c.value <= 0x5A) || (c.value >= 0x61 && c.value <= 0x7A)
    }

    mutating func parseFirstChar() throws(TimeError) -> UInt64? {
        let start = off
        while let c = next() {
            if let d = Self.digit(c) { return d }
            if c.properties.isWhitespace { continue }
            throw .numberExpected(atOffset: start)
        }
        return nil
    }

    static func mul(_ a: UInt64, _ b: UInt64) throws(TimeError) -> UInt64 {
        let (r, o) = a.multipliedReportingOverflow(by: b)
        if o { throw .numberOverflow }
        return r
    }

    static func add(_ a: UInt64, _ b: UInt64) throws(TimeError) -> UInt64 {
        let (r, o) = a.addingReportingOverflow(b)
        if o { throw .numberOverflow }
        return r
    }

    func unitText(_ start: Int, _ end: Int) -> String {
        let bytes = Array(source.utf8)[start..<end]
        return String(decoding: bytes, as: UTF8.self)
    }

    mutating func parseUnit(_ n: UInt64, start: Int, end: Int) throws(TimeError) {
        let unit = unitText(start, end)
        var sec: UInt64
        let nsec: UInt64
        switch unit {
        case "nanos", "nsec", "ns": (sec, nsec) = (0, n)
        case "usec", "us": (sec, nsec) = (0, try Self.mul(n, 1_000))
        case "millis", "msec", "ms": (sec, nsec) = (0, try Self.mul(n, 1_000_000))
        case "seconds", "second", "secs", "sec", "s": (sec, nsec) = (n, 0)
        case "minutes", "minute", "min", "mins", "m": (sec, nsec) = (try Self.mul(n, 60), 0)
        case "hours", "hour", "hr", "hrs", "h": (sec, nsec) = (try Self.mul(n, 3_600), 0)
        case "days", "day", "d": (sec, nsec) = (try Self.mul(n, 86_400), 0)
        case "weeks", "week", "w": (sec, nsec) = (try Self.mul(n, 604_800), 0)
        case "months", "month", "M": (sec, nsec) = (try Self.mul(n, 2_630_016), 0)
        case "years", "year", "y": (sec, nsec) = (try Self.mul(n, 31_557_600), 0)
        default:
            throw .unknownUnit(unit, value: n, start: start, end: end)
        }
        var total = try Self.add(nanos, nsec)
        if total > 1_000_000_000 {
            sec = try Self.add(sec, total / 1_000_000_000)
            total %= 1_000_000_000
        }
        seconds = try Self.add(seconds, sec)
        nanos = total
    }

    mutating func parse() throws(TimeError) -> Duration {
        guard var n = try parseFirstChar() else { throw .empty }
        outer: while true {
            // Rest of the number, then optional whitespace, up to the unit.
            var o = off
            while let c = next() {
                if let d = Self.digit(c) {
                    n = try Self.add(try Self.mul(n, 10), d)
                } else if c.properties.isWhitespace {
                    // skip
                } else if Self.isASCIILetter(c) {
                    break
                } else {
                    throw .invalidCharacter(atOffset: o)
                }
                o = off
            }
            let start = o
            // The unit: letters up to whitespace, a digit or the end.
            o = off
            while let c = next() {
                if let d = Self.digit(c) {
                    try parseUnit(n, start: start, end: o)
                    n = d
                    continue outer
                } else if c.properties.isWhitespace {
                    break
                } else if Self.isASCIILetter(c) {
                    // part of the unit
                } else {
                    throw .invalidCharacter(atOffset: o)
                }
                o = off
            }
            try parseUnit(n, start: start, end: o)
            guard let first = try parseFirstChar() else {
                return try finish()
            }
            n = first
        }
    }

    /// Converts the `(seconds, nanos)` total to a ``Duration``, which is
    /// bounded by `Int64` nanoseconds.
    func finish() throws(TimeError) -> Duration {
        let total = try Self.add(try Self.mul(seconds, 1_000_000_000), nanos)
        guard total <= UInt64(Int64.max) else { throw .numberOverflow }
        return Duration(nanoseconds: Int64(total))
    }
}
