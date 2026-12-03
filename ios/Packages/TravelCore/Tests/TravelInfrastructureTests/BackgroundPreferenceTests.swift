import Foundation
import Testing
@testable import TravelInfrastructure

@Test func automaticLandscapeFollowsDeviceLocalTimeAndBoundaries() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    for (hour, expected) in [(0,"night"),(5,"night"),(6,"day"),(16,"day"),(17,"sunset"),(18,"sunset"),(19,"night"),(23,"night")] {
        let date = calendar.date(from: DateComponents(year:2026,month:11,day:11,hour:hour,minute:0))!
        #expect(BackgroundMode.automatic.resolved(at:date,calendar:calendar).rawValue == expected)
        for mode in [BackgroundMode.day,.sunset,.night] { #expect(mode.resolved(at:date,calendar:calendar) == mode) }
    }
    let instant = Date(timeIntervalSince1970: 0)
    calendar.timeZone = TimeZone(secondsFromGMT: 9 * 3600)!
    #expect(BackgroundMode.automatic.resolved(at:instant,calendar:calendar) == .day)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    #expect(BackgroundMode.automatic.resolved(at:instant,calendar:calendar) == .night)
}

@Test func backgroundPreferenceRoundTripsWithoutChangingOtherSettings() throws {
    let name = "KSTBackgroundTests." + UUID().uuidString
    let defaults = UserDefaults(suiteName:name)!
    defer { defaults.removePersistentDomain(forName:name) }
    defaults.set("keep",forKey:"unrelated")
    let settings = BackgroundPreference(defaults:defaults)
    #expect(settings.load() == .automatic)
    for mode in BackgroundMode.allCases {
        settings.save(mode)
        #expect(BackgroundPreference(defaults:UserDefaults(suiteName:name)!).load() == mode)
        #expect(defaults.string(forKey:"unrelated") == "keep")
    }
    defaults.set("unknown",forKey:BackgroundPreference.key)
    #expect(settings.load() == .automatic)
}
