// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
// Copyright (c) 2026 The bare-swift Project Authors.

/// ISO 8601 date and time parser and formatter.
///
/// A port of the `Iso8601` well-known format from the Rust `time` crate
/// (0.3). It is a superset of ``RFC3339``:
///
/// - **Calendar dates** `2021-01-02`, **ordinal dates** `2021-002` and
///   **week dates** `2021-W01-6`, each in extended (`-` and `:`) or basic
///   (`20210102`) form. One input can't mix the two forms.
/// - **Expanded years**: a sign and six digits, such as `-002021-01-02`.
/// - **Reduced precision** times: `T03`, `T03:04` or `T03:04:05`. The last
///   component can carry a decimal fraction with `.` or `,`, so `T03.5` is
///   03:30:00.
/// - **Offsets** `Z`, `±hh`, `±hhmm` and `±hh:mm`.
///
/// ```swift
/// let c = try ISO8601.parse("2021-W01-2T03:04:05Z")
/// // c is 2021-01-05 03:04:05 UTC
/// try ISO8601.format(c, options: .init(dateKind: .ordinal))
/// // "2021-005T03:04:05.000000000Z"
/// ```
///
/// A parsed value is a ``Calendar``, so a date is required. A time is
/// optional, and an offset can only follow a time. Without an offset,
/// ``Calendar/offsetSeconds`` is `nil`.
public enum ISO8601 {
    /// Formatting options. The defaults match the `time` crate's
    /// `Iso8601::DEFAULT`: extended form, four-digit year, calendar date,
    /// seconds with nine fractional digits, and an offset to the minute.
    public struct Options: Sendable, Equatable, Hashable {
        /// Which parts of the value to write.
        public enum Components: Sendable, Equatable, Hashable {
            /// The date only.
            case date
            /// The date and time, with no offset.
            case dateTime
            /// The date, time and offset.
            case dateTimeOffset
        }

        /// How to write the date.
        public enum DateKind: Sendable, Equatable, Hashable {
            /// Year, month and day: `2021-01-02`.
            case calendar
            /// ISO week-numbering year, week and weekday: `2020-W53-6`.
            case week
            /// Year and day of the year: `2021-002`.
            case ordinal
        }

        /// The smallest time unit written in full. Smaller units are
        /// written as a decimal fraction of it, with `decimalDigits` digits
        /// (0 for none, up to 9). Fractions are truncated, not rounded.
        public enum TimePrecision: Sendable, Equatable, Hashable {
            /// `03.5`
            case hour(decimalDigits: Int)
            /// `03:04.5`
            case minute(decimalDigits: Int)
            /// `03:04:05.5`
            case second(decimalDigits: Int)
        }

        /// How much of the offset to write.
        public enum OffsetPrecision: Sendable, Equatable, Hashable {
            /// Hours only, such as `+01`. Fails if the offset has minutes.
            case hour
            /// Hours and minutes, such as `+01:00`.
            case minute
        }

        public var components: Components
        /// Write `-` and `:` separators (extended form). `false` writes the
        /// basic form, such as `20210102T030405Z`.
        public var useSeparators: Bool
        /// Write the year as a sign and six digits, such as `+002021`.
        /// Without this, the year must be in `0...9999`.
        public var sixDigitYear: Bool
        public var dateKind: DateKind
        public var timePrecision: TimePrecision
        public var offsetPrecision: OffsetPrecision

        public init(
            components: Components = .dateTimeOffset,
            useSeparators: Bool = true,
            sixDigitYear: Bool = false,
            dateKind: DateKind = .calendar,
            timePrecision: TimePrecision = .second(decimalDigits: 9),
            offsetPrecision: OffsetPrecision = .minute
        ) {
            self.components = components
            self.useSeparators = useSeparators
            self.sixDigitYear = sixDigitYear
            self.dateKind = dateKind
            self.timePrecision = timePrecision
            self.offsetPrecision = offsetPrecision
        }

        /// The `time` crate's `Iso8601::DEFAULT`.
        public static let `default` = Options()
    }

    // MARK: - Parsing

    /// Parses an ISO 8601 date, optionally followed by a time and offset.
    ///
    /// - Throws: ``TimeError/invalidFormat(_:)`` when the input doesn't
    ///   match the grammar or has trailing characters, and
    ///   ``TimeError/outOfRange(field:)`` when a field is out of range (for
    ///   example week 53 in a 52-week year, or day 366 in a common year).
    public static func parse(_ s: String) throws(TimeError) -> Calendar {
        var p = ISO8601Parser(Array(s.utf8))
        let date: ISO8601Parser.DateValue
        do {
            date = try p.parseDate()
        } catch {
            throw .invalidFormat(s)
        }
        var time = ISO8601Parser.TimeValue()
        var offset: Int?
        let afterDate = p.index
        if let t = try p.parseTime() {
            time = t
            let afterTime = p.index
            if let o = try p.parseOffset() {
                offset = o
            } else {
                p.index = afterTime
            }
        } else {
            p.index = afterDate
        }
        guard p.isAtEnd else { throw .invalidFormat(s) }

        let cal: Calendar
        switch date {
        case let .calendar(year, month, day):
            cal = Calendar(
                year: year, month: month, day: day,
                hour: time.hour, minute: time.minute, second: time.second,
                nanosecond: time.nanosecond, offsetSeconds: offset
            )
        case let .ordinal(year, ordinal):
            cal = try Calendar.fromOrdinalDate(
                year: year, ordinalDay: ordinal,
                hour: time.hour, minute: time.minute, second: time.second,
                nanosecond: time.nanosecond, offsetSeconds: offset
            )
        case let .week(year, week, weekday):
            cal = try Calendar.fromISOWeekDate(
                year: year, week: week, weekday: weekday,
                hour: time.hour, minute: time.minute, second: time.second,
                nanosecond: time.nanosecond, offsetSeconds: offset
            )
        }
        try cal.validate()
        return cal
    }

    // MARK: - Formatting

    /// Formats a ``Calendar`` as ISO 8601.
    ///
    /// - Throws: ``TimeError/outOfRange(field:)`` with `"year"` when the
    ///   year doesn't fit the year format, `"offsetSeconds"` when the
    ///   components include an offset but ``Calendar/offsetSeconds`` is
    ///   `nil` or has a seconds part, and `"offsetMinute"` when
    ///   ``Options/OffsetPrecision/hour`` is used for an offset with
    ///   minutes. Invalid fields throw as in ``Calendar/validate()``.
    public static func format(_ c: Calendar, options: Options = .default) throws(TimeError) -> String {
        try c.validate()
        var out = ""
        let sep = options.useSeparators

        func appendYear(_ year: Int) throws(TimeError) {
            if options.sixDigitYear {
                guard year >= -999_999 && year <= 999_999 else { throw .outOfRange(field: "year") }
                out.append(year < 0 ? "-" : "+")
                out.append(pad(year.magnitude, 6))
            } else {
                guard year >= 0 && year <= 9_999 else { throw .outOfRange(field: "year") }
                out.append(pad(year.magnitude, 4))
            }
        }

        switch options.dateKind {
        case .calendar:
            try appendYear(c.year)
            if sep { out.append("-") }
            out.append(pad(c.month.magnitude, 2))
            if sep { out.append("-") }
            out.append(pad(c.day.magnitude, 2))
        case .week:
            let w = c.isoWeekDate
            try appendYear(w.year)
            out.append(sep ? "-W" : "W")
            out.append(pad(w.week.magnitude, 2))
            if sep { out.append("-") }
            out.append(String(w.weekday))
        case .ordinal:
            try appendYear(c.year)
            if sep { out.append("-") }
            out.append(pad(c.ordinalDay.magnitude, 3))
        }

        guard options.components != .date else { return out }

        out.append("T")
        let nanosInSecond = UInt64(c.nanosecond)
        let nanosInMinute = UInt64(c.second) * 1_000_000_000 + nanosInSecond
        let nanosInHour = UInt64(c.minute) * 60_000_000_000 + nanosInMinute
        switch options.timePrecision {
        case let .hour(digits):
            out.append(pad(c.hour.magnitude, 2))
            appendFraction(&out, nanosInHour, of: 3_600_000_000_000, digits: digits)
        case let .minute(digits):
            out.append(pad(c.hour.magnitude, 2))
            if sep { out.append(":") }
            out.append(pad(c.minute.magnitude, 2))
            appendFraction(&out, nanosInMinute, of: 60_000_000_000, digits: digits)
        case let .second(digits):
            out.append(pad(c.hour.magnitude, 2))
            if sep { out.append(":") }
            out.append(pad(c.minute.magnitude, 2))
            if sep { out.append(":") }
            out.append(pad(c.second.magnitude, 2))
            appendFraction(&out, nanosInSecond, of: 1_000_000_000, digits: digits)
        }

        guard options.components == .dateTimeOffset else { return out }

        guard let off = c.offsetSeconds, off % 60 == 0 else {
            throw .outOfRange(field: "offsetSeconds")
        }
        if off == 0 {
            out.append("Z")
            return out
        }
        out.append(off < 0 ? "-" : "+")
        let minutes = off.magnitude / 60
        out.append(pad(minutes / 60, 2))
        switch options.offsetPrecision {
        case .hour:
            guard minutes % 60 == 0 else { throw .outOfRange(field: "offsetMinute") }
        case .minute:
            if sep { out.append(":") }
            out.append(pad(minutes % 60, 2))
        }
        return out
    }

    /// Writes `.ddd` for `part / whole`, truncated to `digits` digits.
    /// Integer arithmetic keeps every digit exact.
    private static func appendFraction(_ out: inout String, _ part: UInt64, of whole: UInt64, digits: Int) {
        let digits = min(max(digits, 0), 9)
        guard digits > 0 else { return }
        var scale: UInt64 = 1
        for _ in 0..<digits { scale *= 10 }
        let product = part.multipliedFullWidth(by: scale)
        let value = whole.dividingFullWidth(product).quotient
        out.append(".")
        out.append(pad(value, digits))
    }

    static func pad<T: BinaryInteger>(_ n: T, _ width: Int) -> String {
        var s = String(n)
        while s.count < width { s = "0" + s }
        return s
    }
}

/// Direct translation of the `time` crate's ISO 8601 parsing combinators
/// (`parsing/iso8601.rs` and `parsing/combinator/rfc/iso8601.rs`).
struct ISO8601Parser {
    enum DateValue {
        case calendar(year: Int, month: Int, day: Int)
        case ordinal(year: Int, ordinal: Int)
        case week(year: Int, week: Int, weekday: Int)
    }

    struct TimeValue {
        var hour = 0
        var minute = 0
        var second = 0
        var nanosecond = 0
    }

    /// Whether the input uses the basic or extended form. Every part of
    /// one input must use the same form.
    enum ExtendedKind {
        case basic, extended, unknown

        var maybeExtended: Bool { self != .basic }
        var isExtended: Bool { self == .extended }

        /// Unknown becomes basic. Returns whether the kind is now basic.
        @discardableResult
        mutating func coerceBasic() -> Bool {
            switch self {
            case .basic: return true
            case .extended: return false
            case .unknown: self = .basic; return true
            }
        }

        /// Unknown becomes extended. Returns whether the kind is now extended.
        mutating func coerceExtended() -> Bool {
            switch self {
            case .basic: return false
            case .extended: return true
            case .unknown: self = .extended; return true
            }
        }
    }

    struct Failure: Error {}

    let bytes: [UInt8]
    var index = 0
    var kind = ExtendedKind.unknown

    init(_ bytes: [UInt8]) { self.bytes = bytes }

    var isAtEnd: Bool { index >= bytes.count }

    // MARK: Combinators (each restores nothing on failure; callers save `index`)

    mutating func char(_ c: UInt8) -> Bool {
        guard index < bytes.count, bytes[index] == c else { return false }
        index += 1
        return true
    }

    mutating func digits(_ n: Int) -> Int? {
        guard index + n <= bytes.count else { return nil }
        var v = 0
        for i in index..<(index + n) {
            let b = bytes[i]
            guard b >= 0x30 && b <= 0x39 else { return nil }
            v = v * 10 + Int(b - 0x30)
        }
        index += n
        return v
    }

    mutating func sign() -> Int? {
        if char(UInt8(ascii: "+")) { return 1 }
        if char(UInt8(ascii: "-")) { return -1 }
        return nil
    }

    /// `[±]YYYYYY` or `YYYY`.
    mutating func year() -> Int? {
        let start = index
        if let s = sign() {
            guard let v = digits(6) else { index = start; return nil }
            return s * v
        }
        return digits(4)
    }

    /// Two digits, then an optional `.` or `,` and at least one digit.
    mutating func float() -> (Int, Double?)? {
        let start = index
        guard let integer = digits(2) else { index = start; return nil }
        if char(UInt8(ascii: ".")) || char(UInt8(ascii: ",")) {
            guard index < bytes.count, bytes[index] >= 0x30 && bytes[index] <= 0x39 else {
                index = start
                return nil
            }
            var fraction = 0.0
            var divisor = 1.0
            while index < bytes.count, bytes[index] >= 0x30 && bytes[index] <= 0x39 {
                divisor *= 10
                fraction += Double(bytes[index] - 0x30) / divisor
                index += 1
            }
            return (integer, fraction)
        }
        return (integer, nil)
    }

    // MARK: Date

    mutating func parseDate() throws(Failure) -> DateValue {
        guard let year = year() else { throw Failure() }
        kind = char(UInt8(ascii: "-")) ? .extended : .basic
        let afterYear = index

        // year-month-day
        if let month = digits(2), month >= 1 && month <= 12,
           !kind.isExtended || char(UInt8(ascii: "-")),
           let day = digits(2) {
            return .calendar(year: year, month: month, day: day)
        }
        index = afterYear

        // year-ordinal
        if let ordinal = digits(3) {
            return .ordinal(year: year, ordinal: ordinal)
        }
        index = afterYear

        // year-week-weekday
        if char(UInt8(ascii: "W")),
           let week = digits(2),
           !kind.isExtended || char(UInt8(ascii: "-")),
           let weekday = digits(1), weekday >= 1 && weekday <= 7 {
            return .week(year: year, week: week, weekday: weekday)
        }
        throw Failure()
    }

    // MARK: Time

    /// Parses `T` and a time. Returns `nil` (leaving `index` for the
    /// caller to restore) when there is no valid time here.
    mutating func parseTime() throws(TimeError) -> ISO8601Parser.TimeValue? {
        guard char(UInt8(ascii: "T")) else { return nil }
        var t = TimeValue()

        guard let hourPart = float() else { return nil }
        let (hour, hourFraction) = hourPart
        guard hour <= 23 else { return nil }
        t.hour = hour
        if let f = hourFraction {
            t.minute = Int(f * 60)
            t.second = Int((f * 3_600).truncatingRemainder(dividingBy: 60))
            t.nanosecond = Int((f * 3_600_000_000_000).truncatingRemainder(dividingBy: 1_000_000_000))
            return t
        }

        if char(UInt8(ascii: ":")) {
            guard kind.coerceExtended() else { return nil }
        }

        let beforeMinute = index
        if let minutePart = float() {
            let (minute, minuteFraction) = minutePart
            kind.coerceBasic()
            guard minute <= 59 else { return nil }
            t.minute = minute
            if let f = minuteFraction {
                t.second = Int(f * 60)
                t.nanosecond = Int((f * 60_000_000_000).truncatingRemainder(dividingBy: 1_000_000_000))
                return t
            }
        } else if kind.isExtended {
            return nil  // a colon was present, so minutes are required
        } else {
            index = beforeMinute
            return t
        }

        if kind.isExtended {
            guard char(UInt8(ascii: ":")) else { return t }
        }

        let beforeSecond = index
        if let secondPart = float() {
            let (second, secondFraction) = secondPart
            t.second = second
            if let f = secondFraction {
                t.nanosecond = Int((f * 1_000_000_000).rounded())
            }
        } else if kind.isExtended {
            return nil
        } else {
            index = beforeSecond
        }
        guard t.second <= 59, t.nanosecond <= 999_999_999 else { return nil }
        return t
    }

    // MARK: Offset

    /// Parses `Z`, `±hh`, `±hhmm` or `±hh:mm`. Returns `nil` when there
    /// is no valid offset here.
    mutating func parseOffset() throws(TimeError) -> Int? {
        if char(UInt8(ascii: "Z")) { return 0 }
        guard let s = sign() else { return nil }
        guard let hour = digits(2), hour <= 24 else { return nil }
        if kind.maybeExtended && char(UInt8(ascii: ":")) {
            guard kind.coerceExtended() else { return nil }
        }
        let beforeMinute = index
        var minute = 0
        if let m = digits(2) {
            guard m <= 59 else { return nil }
            minute = m
        } else {
            index = beforeMinute
        }
        kind.coerceBasic()
        return s * (hour * 3_600 + minute * 60)
    }
}
