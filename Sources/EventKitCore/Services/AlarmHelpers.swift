import EventKit

enum AlarmHelpers {
    static func applyRelativeAlarms(_ inputs: [AlarmInput], to item: EKCalendarItem) {
        clearRelativeAlarms(on: item)
        for input in inputs {
            let alarm = EKAlarm(relativeOffset: TimeInterval(input.offsetMinutes) * 60)
            item.addAlarm(alarm)
        }
    }

    static func clearRelativeAlarms(on item: EKCalendarItem) {
        guard let existing = item.alarms else { return }
        for alarm in existing where alarm.absoluteDate == nil && alarm.structuredLocation == nil {
            item.removeAlarm(alarm)
        }
    }
}
