# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/).

## [Unreleased]

## [0.2.1] - 2026-12-20

### Fixed
- Links `libm` on Linux. `ISO8601` parsing uses `Double.rounded()` and `truncatingRemainder(dividingBy:)`, which lower to `round`, `rint` and `fmod`; an executable that depended on swift-time without Foundation failed to link with "undefined reference to 'fmod'". Tests passed because the test runner links libm itself.

## [0.2.0] - 2026-12-18

### Added
- `ISO8601.parse(_:)` and `ISO8601.format(_:options:)`: ISO 8601 dates and times, ported from the `time` crate's `Iso8601` format (0.3.41). Parses calendar (`2021-01-02`), ordinal (`2021-002`) and week (`2021-W01-6`) dates in extended or basic form, expanded six-digit years, reduced-precision times with a decimal fraction on the last component (`T03.5`), and `Z`, `±hh`, `±hhmm` and `±hh:mm` offsets. `ISO8601.Options` mirrors the crate's `Config`: date kind, separators, six-digit years, time precision and fraction digits, offset precision.
- `ISO8601Duration`: ISO 8601 durations (`P1Y2M3DT4H5M6.7S`, `P26W`, and the alternative form `P0001-02-03T04:05:06`), ported from the `iso8601` crate (0.6.2). `toDuration()` uses the crate's nominal 365-day year and 30-day month.
- `HumanDuration.parse(_:)` and `HumanDuration.format(_:)`: human-readable durations such as `"1h 30m"`, ported from the `humantime` crate (2.2.0).
- `Calendar.isoWeekday`, `ordinalDay`, `isoWeekDate`, `isoWeeksInYear(_:)`, `fromISOWeekDate(...)` and `fromOrdinalDate(...)`.
- `TimeError` cases for human-readable durations: `invalidCharacter(atOffset:)`, `numberExpected(atOffset:)`, `unknownUnit(_:value:start:end:)`, `numberOverflow` and `empty`. `TimeError` is documented as non-frozen.

Adds RFC-0046 tranches 42B and 42C. The only source-breaking change is the new `TimeError` cases: an exhaustive `switch` over `TimeError` needs the new cases or a `default:`.

### Changed
- Minimum toolchain raised to Swift 6.4 (`swift-tools-version: 6.4`), per [RFC-0044](https://github.com/bare-swift/bare-swift/blob/main/rfcs/0044-swift-6.4-toolchain-floor.md). CI now builds and tests on Swift 6.4 on macOS and Linux. No source or API changes.

## [0.1.0] - 2026-05-10

### Added
- `Instant` — Sendable, Equatable, Hashable, Comparable wall-clock instant in UTC; signed `Int64` nanoseconds since the Unix epoch (range ±292 years either side of 1970). `+ Duration`, `- Duration`, `Instant - Instant -> Duration`.
- `Duration` — signed `Int64` nanoseconds; constructors for ns/μs/ms/s/min/hr; arithmetic operators (`+`, `-`, unary `-`); Comparable.
- `Calendar` — broken-down civil date with optional UTC `offsetSeconds` (`nil` = local-only). `toInstant()` / `from(_:offsetSeconds:)` round-trip via Howard Hinnant's proleptic-Gregorian `daysFromCivil` algorithm. `validate()` field-range checking; `isLeap(_:)` and `daysInMonth(year:month:)` helpers.
- `RFC3339.parse(_:) throws(TimeError) -> Calendar` and `RFC3339.serialize(_:) -> String` — full RFC 3339 grammar: `Z` and `±HH:MM` offsets, fractional seconds truncated to nanoseconds, date-only / local-datetime forms, lowercase `t`/`z`.
- `RFC1123.parse(_:) throws(TimeError) -> Calendar` and `RFC1123.serialize(_:) -> String` — IMF-fixdate (HTTP `Date:` / `Set-Cookie: Expires=`); permissive on weekday name on parse, strict on month abbreviation and `GMT` suffix; serializer always emits canonical form with weekday recomputed via Sakamoto's algorithm.
- `TimeError` typed-throws enum (`invalidFormat`, `outOfRange`, `invalidOffset`).

Closes the date/time gap committed to in [RFC-0010](https://github.com/bare-swift/bare-swift/blob/main/rfcs/0010-foundation-free-date-time-policy.md). Foundation-tier package; no runtime dependencies.

### Dependencies
- None at runtime. Foundation-free.

### Limitations (out of scope for v0.1)
- IANA timezone database / zone-name resolution. Offsets are carried literally.
- Leap seconds. UTC arithmetic ignores them.
- Locale-aware formatting (English month/weekday names only).
- `Codable` conformance — Foundation-free + non-Codable differentiator.
- Stdlib `Swift.Duration` / `Clock` interop. v0.2 may add bridge functions.
- Asctime-style or non-`GMT` RFC 1123 inputs. Canonical IMF-fixdate only.
