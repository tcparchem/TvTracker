import Foundation

extension AiringSlot {
    /// The weekly slot converted to `calendar`'s time zone, so a 9 PM Eastern show is presented
    /// at the viewer's local time, possibly on a different weekday.
    ///
    /// - Returns: The local weekdays (1 = Sunday) and, when the slot has a fixed time, the hour and
    ///   minute in the viewer's time zone.
    public func localized(
        to calendar: Calendar,
        referenceDate: Date = .now
    ) -> (weekdays: [Int], time: DateComponents?) {
        guard let time, let (hour, minute) = Self.parse(time: time),
            let identifier = timeZoneIdentifier, let sourceZone = TimeZone(identifier: identifier)
        else {
            return (weekdays, nil)
        }

        var sourceCalendar = Calendar(identifier: .gregorian)
        sourceCalendar.timeZone = sourceZone

        var localWeekdays: [Int] = []
        var localTime: DateComponents?
        for weekday in weekdays {
            let matching = DateComponents(hour: hour, minute: minute, weekday: weekday)
            guard
                let occurrence = sourceCalendar.nextDate(
                    after: referenceDate,
                    matching: matching,
                    matchingPolicy: .nextTime
                )
            else { continue }
            let local = calendar.dateComponents([.weekday, .hour, .minute], from: occurrence)
            if let localWeekday = local.weekday { localWeekdays.append(localWeekday) }
            localTime = DateComponents(hour: local.hour, minute: local.minute)
        }
        return (Array(Set(localWeekdays)).sorted(), localTime)
    }

    static func parse(time: String) -> (hour: Int, minute: Int)? {
        let parts = time.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2, (0..<24).contains(parts[0]), (0..<60).contains(parts[1]) else { return nil }
        return (parts[0], parts[1])
    }
}
