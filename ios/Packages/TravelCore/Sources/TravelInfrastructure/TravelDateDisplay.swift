import Foundation
import TravelCore

/// Formats calendar values for display; storage and notification time zones stay unchanged.
public enum TravelDateDisplay {
    public static func date(_ day: LocalDate, locale: String) -> String {
        format(day.description, input: "yyyy-MM-dd", template: "yMMMd", locale: locale)
    }
    public static func month(_ day: LocalDate, locale: String) -> String {
        format(day.description, input: "yyyy-MM-dd", template: "yMMMM", locale: locale)
    }
    public static func time(_ time: LocalTime, locale: String) -> String {
        format(time.description, input: "HH:mm", template: "jm", locale: locale)
    }
    private static func format(_ value: String, input: String, template: String, locale: String) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = input
        guard let date = formatter.date(from: value) else { return value }
        formatter.locale = Locale(identifier: locale)
        formatter.setLocalizedDateFormatFromTemplate(template)
        return formatter.string(from: date)
    }
}
