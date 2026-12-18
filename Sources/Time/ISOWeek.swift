// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
// Copyright (c) 2026 The bare-swift Project Authors.

// ISO 8601 week dates and ordinal dates on `Calendar`.

extension Calendar {
    /// The ISO weekday of this date: 1 is Monday and 7 is Sunday.
    public var isoWeekday: Int {
        Calendar.isoWeekday(daysSinceEpoch: Calendar.daysFromCivil(year: year, month: month, day: day))
    }

    /// The day of the year, from 1 (1 January) to 365, or 366 in a leap year.
    public var ordinalDay: Int {
        Calendar.daysFromCivil(year: year, month: month, day: day)
            - Calendar.daysFromCivil(year: year, month: 1, day: 1) + 1
    }

    /// The ISO 8601 week date: the week-numbering year, the week (1–53)
    /// and the weekday (1 is Monday).
    ///
    /// The week-numbering year can differ from ``year`` in the first and
    /// last days of a year: 2021-01-01 is in week 53 of 2020.
    public var isoWeekDate: (year: Int, week: Int, weekday: Int) {
        let weekday = isoWeekday
        let week = (ordinalDay - weekday + 10) / 7
        if week == 0 {
            return (year - 1, Calendar.isoWeeksInYear(year - 1), weekday)
        }
        if week == 53 && Calendar.isoWeeksInYear(year) == 52 {
            return (year + 1, 1, weekday)
        }
        return (year, week, weekday)
    }

    /// The number of ISO weeks in a week-numbering year: 53 when the year
    /// starts on a Thursday, or is a leap year starting on a Wednesday;
    /// otherwise 52.
    public static func isoWeeksInYear(_ year: Int) -> Int {
        let jan1 = isoWeekday(daysSinceEpoch: daysFromCivil(year: year, month: 1, day: 1))
        if jan1 == 4 || (jan1 == 3 && isLeap(year)) { return 53 }
        return 52
    }

    /// Builds a date from an ISO 8601 week date.
    ///
    /// - Throws: ``TimeError/outOfRange(field:)`` when `week` is not in
    ///   `1...isoWeeksInYear(year)` or `weekday` is not in `1...7`.
    public static func fromISOWeekDate(
        year: Int, week: Int, weekday: Int,
        hour: Int = 0, minute: Int = 0, second: Int = 0, nanosecond: Int = 0,
        offsetSeconds: Int? = 0
    ) throws(TimeError) -> Calendar {
        guard week >= 1 && week <= isoWeeksInYear(year) else { throw .outOfRange(field: "week") }
        guard weekday >= 1 && weekday <= 7 else { throw .outOfRange(field: "weekday") }
        let jan4 = daysFromCivil(year: year, month: 1, day: 4)
        let mondayOfWeek1 = jan4 - (isoWeekday(daysSinceEpoch: jan4) - 1)
        let days = mondayOfWeek1 + (week - 1) * 7 + (weekday - 1)
        let (y, m, d) = civilFromDays(days)
        return Calendar(
            year: y, month: m, day: d,
            hour: hour, minute: minute, second: second, nanosecond: nanosecond,
            offsetSeconds: offsetSeconds
        )
    }

    /// Builds a date from an ordinal date (year and day of the year).
    ///
    /// - Throws: ``TimeError/outOfRange(field:)`` when `ordinalDay` is not
    ///   in `1...365`, or `1...366` in a leap year.
    public static func fromOrdinalDate(
        year: Int, ordinalDay: Int,
        hour: Int = 0, minute: Int = 0, second: Int = 0, nanosecond: Int = 0,
        offsetSeconds: Int? = 0
    ) throws(TimeError) -> Calendar {
        guard ordinalDay >= 1 && ordinalDay <= (isLeap(year) ? 366 : 365) else {
            throw .outOfRange(field: "ordinal")
        }
        let (y, m, d) = civilFromDays(daysFromCivil(year: year, month: 1, day: 1) + ordinalDay - 1)
        return Calendar(
            year: y, month: m, day: d,
            hour: hour, minute: minute, second: second, nanosecond: nanosecond,
            offsetSeconds: offsetSeconds
        )
    }

    /// 1 = Monday … 7 = Sunday. 1970-01-01 was a Thursday.
    static func isoWeekday(daysSinceEpoch days: Int) -> Int {
        ((days % 7) + 7 + 3) % 7 + 1
    }
}
