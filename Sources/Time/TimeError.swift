// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
// Copyright (c) 2026 The bare-swift Project Authors.

/// Errors thrown by the ``RFC3339``, ``RFC1123``, ``ISO8601`` and
/// ``HumanDuration`` parsers, and by ``Calendar/toInstant()`` when its
/// fields are inconsistent.
///
/// This enum is not frozen: a later release may add cases. Include a
/// `default:` case when you `switch` over it.
public enum TimeError: Error, Equatable, Sendable {
    /// Input did not match the expected format.
    case invalidFormat(String)

    /// A field (year / month / day / hour / minute / second / nanosecond)
    /// fell outside its allowed range.
    case outOfRange(field: String)

    /// Timezone offset string could not be parsed.
    case invalidOffset(String)

    /// ``HumanDuration``: a character that is not an ASCII letter, a digit
    /// or whitespace. The associated value is its UTF-8 byte offset.
    case invalidCharacter(atOffset: Int)

    /// ``HumanDuration``: a span did not start with a number, as in
    /// `"m sec"` or `"2 hours min"`. The associated value is the UTF-8
    /// byte offset where the number was expected.
    case numberExpected(atOffset: Int)

    /// ``HumanDuration``: a missing or unrecognized unit. Carries the unit
    /// text (empty when the input ends after a number), the number before
    /// it, and the unit's UTF-8 byte range `start..<end`.
    case unknownUnit(String, value: UInt64, start: Int, end: Int)

    /// ``HumanDuration``: a number, or the total, is too large for
    /// ``Duration`` (about 292 years).
    case numberOverflow

    /// ``HumanDuration``: the input was empty or only whitespace.
    case empty
}
