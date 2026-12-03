import Foundation

/// Device presentation preference; deliberately separate from travel/learning backups.
public enum BackgroundMode: String, CaseIterable, Sendable {
    case automatic, day, sunset, night
    public func resolved(at date: Date, calendar: Calendar = .autoupdatingCurrent) -> BackgroundMode {
        guard self == .automatic else { return self }
        switch calendar.component(.hour, from: date) {
        case 6..<17: return .day
        case 17..<19: return .sunset
        default: return .night
        }
    }
}

public struct BackgroundPreference {
    public static let key = "travel.backgroundMode"
    private let defaults: UserDefaults
    public init(defaults: UserDefaults) { self.defaults = defaults }
    public func load() -> BackgroundMode { BackgroundMode(rawValue: defaults.string(forKey: Self.key) ?? "") ?? .automatic }
    public func save(_ mode: BackgroundMode) { defaults.set(mode.rawValue, forKey: Self.key) }
}
