// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
// Copyright (c) 2026 The bare-swift Project Authors.

/// An ISO 8601 duration such as `P1Y2M3DT4H5M6.7S` or `P26W`.
///
/// A port of the duration support in the Rust `iso8601` crate (0.6). The
/// components are kept as written, because years, months and days have
/// no fixed length: `P1M` is not a number of seconds until it is applied
/// to a date. Use ``toDuration()`` for the crate's nominal conversion.
///
/// Three forms are parsed:
///
/// - **Designators**: `P` then any of `nY`, `nM`, `nW`, `nD`, in that
///   order, then optionally `T` and any of `nH`, `nM`, `nS`, in that order.
///   Seconds can have a fraction with `.` or `,`. At least one component is
///   required.
/// - **Weeks**: `PnW`.
/// - **Alternative form**: `P` then a date and time,
///   `PYYYY-MM-DDThh:mm:ss` or `PYYYYMMDDThhmmss`, with an optional
///   seconds fraction.
///
/// ```swift
/// let d = try ISO8601Duration.parse("PT1H30M")
/// d.hours    // 1
/// d.minutes  // 30
/// try d.toDuration()  // 5 400 s
/// d.description       // "PT1H30M"
/// ```
public struct ISO8601Duration: Sendable, Equatable, Hashable, CustomStringConvertible {
    public var years: Int
    public var months: Int
    public var weeks: Int
    public var days: Int
    public var hours: Int
    public var minutes: Int
    public var seconds: Int
    /// The fraction of a second, in nanoseconds (`0..<1_000_000_000`).
    public var nanoseconds: Int

    public init(
        years: Int = 0, months: Int = 0, weeks: Int = 0, days: Int = 0,
        hours: Int = 0, minutes: Int = 0, seconds: Int = 0, nanoseconds: Int = 0
    ) {
        self.years = years
        self.months = months
        self.weeks = weeks
        self.days = days
        self.hours = hours
        self.minutes = minutes
        self.seconds = seconds
        self.nanoseconds = nanoseconds
    }

    /// Whether every component is zero.
    public var isZero: Bool {
        self == ISO8601Duration()
    }

    /// Converts to a ``Duration`` the way the `iso8601` crate does: a year
    /// is 365 days, a month is 30 days and a week is 7 days.
    ///
    /// - Throws: ``TimeError/numberOverflow`` when the result doesn't fit
    ///   in ``Duration`` (about 292 years), and
    ///   ``TimeError/outOfRange(field:)`` for a negative component.
    public func toDuration() throws(TimeError) -> Duration {
        let parts: [(Int, Int64, String)] = [
            (years, 365 * 86_400, "years"), (months, 30 * 86_400, "months"),
            (weeks, 7 * 86_400, "weeks"), (days, 86_400, "days"),
            (hours, 3_600, "hours"), (minutes, 60, "minutes"), (seconds, 1, "seconds"),
        ]
        var total: Int64 = 0
        for (value, unit, name) in parts {
            guard value >= 0 else { throw .outOfRange(field: name) }
            let (secs, o1) = Int64(value).multipliedReportingOverflow(by: unit)
            let (ns, o2) = secs.multipliedReportingOverflow(by: 1_000_000_000)
            let (sum, o3) = total.addingReportingOverflow(ns)
            if o1 || o2 || o3 { throw .numberOverflow }
            total = sum
        }
        guard nanoseconds >= 0 && nanoseconds < 1_000_000_000 else {
            throw .outOfRange(field: "nanoseconds")
        }
        let (sum, o) = total.addingReportingOverflow(Int64(nanoseconds))
        if o { throw .numberOverflow }
        return Duration(nanoseconds: sum)
    }

    /// The designator form, such as `P1Y2M3DT4H5M6.7S`. Zero components
    /// are left out, and a zero duration is `P0D`. The seconds fraction is
    /// written with as many digits as it needs.
    public var description: String {
        if isZero { return "P0D" }
        var out = "P"
        if years > 0 { out += "\(years)Y" }
        if months > 0 { out += "\(months)M" }
        if weeks > 0 { out += "\(weeks)W" }
        if days > 0 { out += "\(days)D" }
        if hours > 0 || minutes > 0 || seconds > 0 || nanoseconds > 0 {
            out += "T"
            if hours > 0 { out += "\(hours)H" }
            if minutes > 0 { out += "\(minutes)M" }
            if nanoseconds > 0 {
                var frac = ISO8601.pad(nanoseconds, 9)
                while frac.last == "0" { frac.removeLast() }
                out += "\(seconds).\(frac)S"
            } else if seconds > 0 {
                out += "\(seconds)S"
            }
        }
        return out
    }

    /// Parses an ISO 8601 duration.
    ///
    /// - Throws: ``TimeError/invalidFormat(_:)`` when the input matches
    ///   none of the forms, and ``TimeError/numberOverflow`` when a
    ///   component doesn't fit in `Int`.
    public static func parse(_ s: String) throws(TimeError) -> ISO8601Duration {
        let bytes = Array(s.utf8)
        var p = DurationParser(bytes: bytes)
        if let d = try p.designators(), p.isAtEnd { return d }
        p.index = 0
        if let d = p.alternative(), p.isAtEnd { return d }
        throw .invalidFormat(s)
    }
}

/// Parser for ``ISO8601Duration``.
struct DurationParser {
    let bytes: [UInt8]
    var index = 0

    var isAtEnd: Bool { index >= bytes.count }

    mutating func char(_ c: Character) -> Bool {
        guard index < bytes.count, bytes[index] == c.asciiValue! else { return false }
        index += 1
        return true
    }

    func isDigit(at i: Int) -> Bool {
        i < bytes.count && bytes[i] >= 0x30 && bytes[i] <= 0x39
    }

    /// One or more digits.
    mutating func number() throws(TimeError) -> Int? {
        guard isDigit(at: index) else { return nil }
        var v = 0
        while isDigit(at: index) {
            let (m, o1) = v.multipliedReportingOverflow(by: 10)
            let (a, o2) = m.addingReportingOverflow(Int(bytes[index] - 0x30))
            if o1 || o2 { throw .numberOverflow }
            v = a
            index += 1
        }
        return v
    }

    /// Exactly `n` digits.
    mutating func digits(_ n: Int) -> Int? {
        var v = 0
        for i in index..<(index + n) {
            guard isDigit(at: i) else { return nil }
            v = v * 10 + Int(bytes[i] - 0x30)
        }
        index += n
        return v
    }

    /// A fraction after `.` or `,`: at least one digit, kept to nanoseconds.
    mutating func fraction() -> Int? {
        let start = index
        guard char(".") || char(","), isDigit(at: index) else {
            index = start
            return nil
        }
        var ns = 0
        var count = 0
        while isDigit(at: index) {
            if count < 9 {
                ns = ns * 10 + Int(bytes[index] - 0x30)
                count += 1
            }
            index += 1
        }
        while count < 9 { ns *= 10; count += 1 }
        return ns
    }

    /// `n` followed by `designator`, or `nil` with `index` restored.
    mutating func component(_ designator: Character) throws(TimeError) -> Int? {
        let start = index
        guard let n = try number(), char(designator) else {
            index = start
            return nil
        }
        return n
    }

    /// `P[nY][nM][nW][nD][T[nH][nM][n[.f]S]]`
    mutating func designators() throws(TimeError) -> ISO8601Duration? {
        guard char("P") else { return nil }
        var d = ISO8601Duration()
        var any = false
        if let v = try component("Y") { d.years = v; any = true }
        if let v = try component("M") { d.months = v; any = true }
        if let v = try component("W") { d.weeks = v; any = true }
        if let v = try component("D") { d.days = v; any = true }
        if char("T") {
            var anyTime = false
            if let v = try component("H") { d.hours = v; anyTime = true }
            if let v = try component("M") { d.minutes = v; anyTime = true }
            let start = index
            if let v = try number() {
                if let ns = fraction() { d.nanoseconds = ns }
                if char("S") {
                    d.seconds = v
                    anyTime = true
                } else {
                    index = start
                    d.nanoseconds = 0
                }
            }
            // `T` must introduce at least one time component.
            guard anyTime else { return nil }
            any = true
        }
        return any ? d : nil
    }

    /// `PYYYY[-]MM[-]DDThh[:]mm[[:]ss][.f]`
    mutating func alternative() -> ISO8601Duration? {
        guard char("P") else { return nil }
        guard let y = digits(4) else { return nil }
        let extended = char("-")
        guard let mo = digits(2), mo >= 1 && mo <= 12 else { return nil }
        if extended && !char("-") { return nil }
        guard let d = digits(2), d >= 1 && d <= 31 else { return nil }
        guard char("T") else { return nil }
        guard let h = digits(2), h <= 24 else { return nil }
        _ = char(":")
        guard let mi = digits(2), mi <= 59 else { return nil }
        var s = 0
        let beforeSecond = index
        _ = char(":")
        if let v = digits(2), v <= 60 {
            s = v
        } else {
            index = beforeSecond
        }
        let ns = fraction() ?? 0
        return ISO8601Duration(
            years: y, months: mo, days: d, hours: h, minutes: mi, seconds: s, nanoseconds: ns
        )
    }
}
