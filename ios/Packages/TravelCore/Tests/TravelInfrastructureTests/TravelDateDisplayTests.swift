import Foundation
import Testing
import TravelCore
@testable import TravelInfrastructure

@Test func localDatesUseTheGuideLanguageWithoutChangingStoredValues() throws {
    let day = try LocalDate("2026-11-02")
    #expect(TravelDateDisplay.date(day, locale: "en") == "Nov 2, 2026")
    #expect(TravelDateDisplay.date(day, locale: "ja") == "2026年11月2日")
    for locale in ["zh-Hans", "zh-Hant"] {
        #expect(TravelDateDisplay.date(day, locale: locale) == "2026年11月2日")
    }
    #expect(TravelDateDisplay.month(day, locale: "en") == "November 2026")
    #expect(TravelDateDisplay.month(day, locale: "ja") == "2026年11月")
    #expect(day.description == "2026-11-02")
    #expect(String(data: try JSONEncoder().encode(day), encoding: .utf8) == "\"2026-11-02\"")
}

@Test func wallClockTimesKeepTheirHourAndFollowLocaleConventions() throws {
    let time = try LocalTime("18:05")
    let english = TravelDateDisplay.time(time, locale: "en")
    #expect(english.contains("6:05") && english.contains("PM"))
    #expect(TravelDateDisplay.time(time, locale: "ja") == "18:05")
    #expect(TravelDateDisplay.time(time, locale: "zh-Hans") == "18:05")
    #expect(TravelDateDisplay.time(time, locale: "zh-Hant").contains("6:05"))
    #expect(time.description == "18:05")
    #expect(TravelDateDisplay.date(try LocalDate("2024-02-29"), locale: "ja") == "2024年2月29日")
}
