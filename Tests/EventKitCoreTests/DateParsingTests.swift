import EventKitCore
import XCTest

final class DateParsingTests: XCTestCase {
    func testParseOffsetDateTimeRequiresOffset() throws {
        XCTAssertThrowsError(try DateParsing.parseOffsetDateTime("2026-04-08T10:00:00", fieldName: "start"))
        XCTAssertNoThrow(try DateParsing.parseOffsetDateTime("2026-04-08T10:00:00+09:00", fieldName: "start"))
    }

    func testParseDateOnly() throws {
        let dateOnly = try DateParsing.parseDateOnly("2026-04-08", fieldName: "dueDate")
        XCTAssertEqual(dateOnly.formatted(), "2026-04-08")
    }

    func testParseEventRangeForTimedEvent() throws {
        let range = try DateParsing.parseEventRange(
            start: "2026-04-08T10:00:00+09:00",
            end: "2026-04-08T11:00:00+09:00"
        )
        XCTAssertFalse(range.allDay)
        XCTAssertLessThan(range.startDate, range.endDate)
    }

    func testParseEventRangeForAllDayEvent() throws {
        // Single-day all-day event
        let range = try DateParsing.parseEventRange(start: "2026-04-08", end: "2026-04-08")
        XCTAssertTrue(range.allDay)
        XCTAssertEqual(DateParsing.formatEventStart(range.startDate, allDay: true), "2026-04-08")
        // endDate is exclusive (+1 day) before EventKit normalization.
        // After EventKit saves and reads back, it becomes inclusive.
        // This test verifies the parse round-trip without EventKit.
        XCTAssertEqual(DateParsing.formatEventEnd(range.endDate, allDay: true), "2026-04-09")

        // Multi-day all-day event
        let range2 = try DateParsing.parseEventRange(start: "2026-04-08", end: "2026-04-10")
        XCTAssertTrue(range2.allDay)
        XCTAssertEqual(DateParsing.formatEventStart(range2.startDate, allDay: true), "2026-04-08")
        XCTAssertEqual(DateParsing.formatEventEnd(range2.endDate, allDay: true), "2026-04-11")
    }

    func testParseEventRangeRejectsMixedFormats() {
        XCTAssertThrowsError(try DateParsing.parseEventRange(start: "2026-04-08", end: "2026-04-08T10:00:00+09:00"))
    }

    // MARK: - Relative date tokens

    // Fixed instant: 2026-06-10T10:00:00 in JST.
    private let jst = TimeZone(identifier: "Asia/Tokyo")!
    private var fixedNow: Date { instant(2026, 6, 10, 10, 0, 0, jst) }

    /// Build an absolute instant from wall-clock components in a given timezone.
    /// Note: `DateParsing.formatDateTime` renders in the machine-local timezone,
    /// so these tests assert on absolute `Date` equality (TZ-independent) rather
    /// than on formatted strings, except where `DateOnly` is compared directly.
    private func instant(_ y: Int, _ mo: Int, _ d: Int, _ h: Int, _ mi: Int, _ s: Int, _ tz: TimeZone) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = tz
        return calendar.date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: mi, second: s))!
    }

    func testRelativeTokenParsing() {
        XCTAssertEqual(RelativeDate.parse("today"), .today)
        XCTAssertEqual(RelativeDate.parse("TOMORROW"), .tomorrow)
        XCTAssertEqual(RelativeDate.parse(" Yesterday "), .yesterday)
        XCTAssertEqual(RelativeDate.parse("+3d"), .days(3))
        XCTAssertEqual(RelativeDate.parse("-2d"), .days(-2))
        XCTAssertEqual(RelativeDate.parse("+6h"), .hours(6))
        XCTAssertEqual(RelativeDate.parse("-12H"), .hours(-12))

        // Not relative tokens -> nil so callers fall back to ISO parsing.
        XCTAssertNil(RelativeDate.parse("2026-04-08"))
        XCTAssertNil(RelativeDate.parse("2026-04-08T10:00:00+09:00"))
        XCTAssertNil(RelativeDate.parse("+0d"))   // N must be positive
        XCTAssertNil(RelativeDate.parse("-0h"))
        XCTAssertNil(RelativeDate.parse("3d"))    // sign required
        XCTAssertNil(RelativeDate.parse("+d"))    // digits required
        XCTAssertNil(RelativeDate.parse("+1w"))   // unsupported unit
        XCTAssertNil(RelativeDate.parse("+1.5d"))
        XCTAssertNil(RelativeDate.parse("tomorrow 18:00"))
    }

    func testDateTimeContextDayBoundaryTokens() throws {
        let today = try DateParsing.parseDateTimeAllowingRelative("today", fieldName: "start", now: fixedNow, timeZone: jst)
        XCTAssertTrue(today.wasRelative)
        XCTAssertEqual(today.date, instant(2026, 6, 10, 0, 0, 0, jst))

        let tomorrow = try DateParsing.parseDateTimeAllowingRelative("tomorrow", fieldName: "end", now: fixedNow, timeZone: jst)
        XCTAssertEqual(tomorrow.date, instant(2026, 6, 11, 0, 0, 0, jst))

        let yesterday = try DateParsing.parseDateTimeAllowingRelative("yesterday", fieldName: "start", now: fixedNow, timeZone: jst)
        XCTAssertEqual(yesterday.date, instant(2026, 6, 9, 0, 0, 0, jst))
    }

    func testDateTimeContextContinuousOffsets() throws {
        // +Nd / -Nd are continuous (now ± N*24h), not day boundaries.
        let plus3d = try DateParsing.resolveDateTime(.days(3), now: fixedNow, timeZone: jst)
        XCTAssertEqual(plus3d, instant(2026, 6, 13, 10, 0, 0, jst))

        let minus2d = try DateParsing.resolveDateTime(.days(-2), now: fixedNow, timeZone: jst)
        XCTAssertEqual(minus2d, instant(2026, 6, 8, 10, 0, 0, jst))

        // +Nh / -Nh add hours to the current instant.
        let plus6h = try DateParsing.resolveDateTime(.hours(6), now: fixedNow, timeZone: jst)
        XCTAssertEqual(plus6h, instant(2026, 6, 10, 16, 0, 0, jst))

        let minus12h = try DateParsing.resolveDateTime(.hours(-12), now: fixedNow, timeZone: jst)
        XCTAssertEqual(minus12h, instant(2026, 6, 9, 22, 0, 0, jst))
    }

    func testDateTimeContextFallsBackToISO() throws {
        let resolved = try DateParsing.parseDateTimeAllowingRelative(
            "2026-04-08T10:00:00+09:00",
            fieldName: "start",
            now: fixedNow,
            timeZone: jst
        )
        XCTAssertFalse(resolved.wasRelative)
        XCTAssertEqual(resolved.date, instant(2026, 4, 8, 10, 0, 0, jst))
    }

    func testStartTodayEndTomorrowSpansExactlyOneDay() throws {
        let start = try DateParsing.parseDateTimeAllowingRelative("today", fieldName: "start", now: fixedNow, timeZone: jst)
        let end = try DateParsing.parseDateTimeAllowingRelative("tomorrow", fieldName: "end", now: fixedNow, timeZone: jst)
        XCTAssertEqual(end.date.timeIntervalSince(start.date), 86_400)
    }

    func testDateOnlyContextTokens() throws {
        let today = try DateParsing.parseDateValueAllowingRelative("today", fieldName: "dueDate", now: fixedNow, timeZone: jst)
        XCTAssertTrue(today.wasRelative)
        XCTAssertEqual(today.value, .dateOnly(DateOnly(year: 2026, month: 6, day: 10)))

        let tomorrow = try DateParsing.parseDateValueAllowingRelative("tomorrow", fieldName: "dueDate", now: fixedNow, timeZone: jst)
        XCTAssertEqual(tomorrow.value, .dateOnly(DateOnly(year: 2026, month: 6, day: 11)))

        let yesterday = try DateParsing.parseDateValueAllowingRelative("yesterday", fieldName: "dueDate", now: fixedNow, timeZone: jst)
        XCTAssertEqual(yesterday.value, .dateOnly(DateOnly(year: 2026, month: 6, day: 9)))

        // +Nd in date-only context counts whole days from today.
        let plus5d = try DateParsing.parseDateValueAllowingRelative("+5d", fieldName: "dueDate", now: fixedNow, timeZone: jst)
        XCTAssertEqual(plus5d.value, .dateOnly(DateOnly(year: 2026, month: 6, day: 15)))

        let minus1d = try DateParsing.parseDateValueAllowingRelative("-1d", fieldName: "dueDate", now: fixedNow, timeZone: jst)
        XCTAssertEqual(minus1d.value, .dateOnly(DateOnly(year: 2026, month: 6, day: 9)))
    }

    func testDateOnlyContextRejectsHourOffsets() {
        XCTAssertThrowsError(
            try DateParsing.parseDateValueAllowingRelative("+6h", fieldName: "dueDate", now: fixedNow, timeZone: jst)
        ) { error in
            guard case AppError.invalidArgument(let message, _, _) = error else {
                return XCTFail("Expected invalidArgument, got \(error)")
            }
            XCTAssertTrue(message.contains("date-only"), "message should explain date-only restriction: \(message)")
        }
        XCTAssertThrowsError(
            try DateParsing.resolveDateOnly(.hours(-3), fieldName: "dueDate", now: fixedNow, timeZone: jst)
        )
    }

    func testDateOnlyFallsBackToISOAndDateOnly() throws {
        let dateOnly = try DateParsing.parseDateValueAllowingRelative("2026-04-08", fieldName: "dueDate", now: fixedNow, timeZone: jst)
        XCTAssertFalse(dateOnly.wasRelative)
        XCTAssertEqual(dateOnly.value, .dateOnly(DateOnly(year: 2026, month: 4, day: 8)))

        let dateTime = try DateParsing.parseDateValueAllowingRelative("2026-04-08T18:00:00+09:00", fieldName: "dueDate", now: fixedNow, timeZone: jst)
        XCTAssertFalse(dateTime.wasRelative)
        if case .dateTime = dateTime.value {} else {
            XCTFail("Expected dateTime, got \(dateTime.value)")
        }
    }

    func testTimeZoneBoundaryAffectsToday() throws {
        let utc = TimeZone(identifier: "UTC")!
        // Instant on different calendar days depending on TZ:
        // 2026-06-10T16:00:00Z == 2026-06-11T01:00:00+09:00 (JST).
        let boundary = instant(2026, 6, 10, 16, 0, 0, utc)

        // `today` resolves to that TZ's local midnight, which is a different
        // absolute instant per TZ.
        let jstToday = try DateParsing.resolveDateTime(.today, now: boundary, timeZone: jst)
        XCTAssertEqual(jstToday, instant(2026, 6, 11, 0, 0, 0, jst))

        let utcToday = try DateParsing.resolveDateTime(.today, now: boundary, timeZone: utc)
        XCTAssertEqual(utcToday, instant(2026, 6, 10, 0, 0, 0, utc))

        // Date-only context: same instant lands on different YYYY-MM-DD per TZ.
        let jstDateOnly = try DateParsing.resolveDateOnly(.today, fieldName: "dueDate", now: boundary, timeZone: jst)
        XCTAssertEqual(jstDateOnly.formatted(), "2026-06-11")

        let utcDateOnly = try DateParsing.resolveDateOnly(.today, fieldName: "dueDate", now: boundary, timeZone: utc)
        XCTAssertEqual(utcDateOnly.formatted(), "2026-06-10")
    }

    func testEventRangeAllowingRelativeMixedRelativeAndISO() throws {
        // Relative date-only token + ISO date-only -> both date-only, all-day event.
        let allDay = try DateParsing.parseEventRangeAllowingRelative(
            start: "today",
            end: "2026-06-12",
            now: fixedNow,
            timeZone: jst
        )
        XCTAssertTrue(allDay.allDay)
        // start is the relative "today" resolved to local midnight.
        XCTAssertEqual(allDay.startDate, instant(2026, 6, 10, 0, 0, 0, jst))
        // end is exclusive (+1 day past the inclusive 2026-06-12).
        XCTAssertEqual(allDay.endDate, instant(2026, 6, 13, 0, 0, 0, jst))
    }

    func testEventRangeRejectsRelativeDateOnlyMixedWithDateTime() {
        // "today" in a date-only-capable context resolves to date-only, so pairing
        // it with an ISO datetime end violates the same-format rule.
        XCTAssertThrowsError(
            try DateParsing.parseEventRangeAllowingRelative(
                start: "today",
                end: "2026-06-10T18:00:00+09:00",
                now: fixedNow,
                timeZone: jst
            )
        )
    }

    // MARK: - Hour offsets in event start/end

    func testEventRangeAcceptsHourOffsetsAsTimedEvent() throws {
        let range = try DateParsing.parseEventRangeAllowingRelative(
            start: "+1h",
            end: "+2h",
            now: fixedNow,
            timeZone: jst
        )
        XCTAssertFalse(range.allDay)
        XCTAssertEqual(range.startDate, fixedNow.addingTimeInterval(3_600))
        XCTAssertEqual(range.endDate, fixedNow.addingTimeInterval(7_200))
    }

    func testEventRangeAcceptsHourOffsetMixedWithISODateTime() throws {
        let range = try DateParsing.parseEventRangeAllowingRelative(
            start: "-1h",
            end: "2026-06-10T12:00:00+09:00",
            now: fixedNow,
            timeZone: jst
        )
        XCTAssertFalse(range.allDay)
        XCTAssertEqual(range.startDate, instant(2026, 6, 10, 9, 0, 0, jst))
    }

    func testEventRangeRejectsHourOffsetMixedWithDayToken() {
        // "+1h" is timed, "tomorrow" is date-only: same-format rule applies.
        XCTAssertThrowsError(
            try DateParsing.parseEventRangeAllowingRelative(start: "+1h", end: "tomorrow", now: fixedNow, timeZone: jst)
        )
    }

    func testHourOffsetResolvesToDateTimeOnlyWhenAllowed() throws {
        let resolved = try DateParsing.parseDateValueAllowingRelative(
            "+6h", fieldName: "start", allowHourOffsets: true, now: fixedNow, timeZone: jst
        )
        XCTAssertTrue(resolved.wasRelative)
        XCTAssertEqual(resolved.value, .dateTime(fixedNow.addingTimeInterval(6 * 3_600)))
        // Reminder dueDate keeps rejecting hour offsets.
        XCTAssertThrowsError(try DateParsing.parseReminderDueDateAllowingRelative("+6h", now: fixedNow, timeZone: jst))
    }
}
