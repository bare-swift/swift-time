# Test-parity exceptions

Per [RFC-0002](https://github.com/bare-swift/bare-swift/blob/main/rfcs/0002-test-parity-policy.md), this file records which upstream tests are ported and where the port differs. All upstream cases are inline `#[test]` assertions, so they are ported inline rather than as fixture files.

## `humantime` 2.2.0 → `HumanDuration`

Source: `src/duration.rs`, `mod test`. Ported in `HumanDurationTests.swift`.

| Upstream test | Status |
|---|---|
| `test_units`, `test_combo`, `test_overlow`, `all_86400_seconds` | Ported unchanged. |
| `test_nice_error_message`, `test_error_cases` | Ported. Upstream compares `Display` strings; the port compares the equivalent `TimeError` values (same offsets, unit text and value). |
| `random_second`, `random_any` | Ported with a fixed SplitMix64 stream instead of `rand`, and an upper bound of `Int64.max` nanoseconds (about 292 years) instead of 253 370 764 800 s. `Duration` is signed `Int64` nanoseconds; parsing a larger value throws `numberOverflow`. |

Negative durations do not exist upstream. `format` writes them with a leading `-`, which `parse` rejects.

## `time` 0.3.41 → `ISO8601`

Source: `tests/parsing.rs` (`iso_8601`, `iso_8601_error`) and `tests/formatting.rs` (`iso_8601`, `iso_8601_issue_678`). Ported in `ISO8601Tests.swift`.

- `OffsetDateTime`, `UtcDateTime` and `PrimitiveDateTime` cases are ported. They all parse to a `Calendar`; `offsetSeconds` is `nil` when the input has no offset.
- `UtcOffset::parse("+07")` and `UtcOffset::parse("+0304")` are not ported. `ISO8601.parse` returns a `Calendar`, which always has a date, so offset-only and time-only inputs are rejected.
- Leap seconds (`:60`) parse upstream but fail conversion to most types; `Calendar` has no leap seconds, so the port rejects them during parsing.
- `Iso8601::PARSING` (a parse-only config that panics when formatting) has no equivalent; `ISO8601.parse` takes no options.
- Formatting writes fractions with exact integer arithmetic. Upstream truncates through `f64`; the results agree on every upstream vector.

## `iso8601` 0.6.2 → `ISO8601Duration`

Source: `tests/lib.rs` (`test_duration_ymdhms`, `test_duration_weeks`), `src/parsers/tests.rs` (duration cases) and `src/display.rs` (`test_duration_reparse`). Ported in `ISO8601DurationTests.swift`.

- Upstream stores milliseconds; the port keeps the seconds fraction to nanoseconds. Every upstream vector has at most three fraction digits, so values agree.
- Upstream `Display` writes milliseconds without padding (5 ms becomes `1.5S`, which re-parses as 500 ms). The port writes the exact fraction (`1.005S`).
- Upstream accepts `PT` with no time component as zero; the port rejects it, as ISO 8601 requires at least one component after `T`.
- Upstream accepts weeks only on their own (`PnW`). The port also accepts `W` between months and days (`P1W2D`), as ISO 8601-2 allows, so that every value it formats can be parsed.
- The alternative form `P2018-04-27T00:00:00` parses, but its nominal length (63 652 348 800 s) exceeds `Duration`, so `toDuration()` throws `numberOverflow`. Upstream converts to `std::time::Duration`, which has a `u64` seconds range.
- Upstream panics on a component that overflows `u32`; the port throws `numberOverflow` past `Int.max`.
- The alternative form's optional time-zone suffix (parsed and ignored upstream) is not accepted.
