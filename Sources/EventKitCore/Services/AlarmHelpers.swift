import EventKit

enum AlarmHelpers {
    /// Validates every input and builds the alarms without touching any item, so
    /// a bad entry fails before anything is changed.
    static func makeAlarms(_ inputs: [AlarmInput]) throws -> [EKAlarm] {
        try inputs.enumerated().map { index, input in
            let field = "alarms[\(index)]"
            switch (input.offsetMinutes, input.absoluteDate) {
            case let (offset?, nil):
                return EKAlarm(relativeOffset: TimeInterval(offset) * 60)
            case let (nil, rawDate?):
                let date = try DateParsing.parseDateTimeAllowingRelative(rawDate, fieldName: "\(field).absoluteDate").date
                return EKAlarm(absoluteDate: date)
            default:
                throw AppError.invalidArgument(
                    message: "\(field) must have exactly one of offsetMinutes or absoluteDate",
                    details: ["field": field]
                )
            }
        }
    }

    /// Replaces every time-based alarm (relative and absolute) on `item` with
    /// `alarms`. Geofence alarms are left alone.
    static func replaceTimeAlarms(with alarms: [EKAlarm], on item: EKCalendarItem) {
        clearTimeAlarms(on: item)
        for alarm in alarms {
            item.addAlarm(alarm)
        }
    }

    static func clearTimeAlarms(on item: EKCalendarItem) {
        guard let existing = item.alarms else { return }
        for alarm in existing where alarm.structuredLocation == nil {
            item.removeAlarm(alarm)
        }
    }

    static func hasRelativeTimeAlarm(_ item: EKCalendarItem) -> Bool {
        item.alarms?.contains { $0.absoluteDate == nil && $0.structuredLocation == nil } ?? false
    }
}
