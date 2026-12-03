import Foundation

public enum LearningSwipe {
    public static func rating(dx: Double, dy: Double, width: Double, cancelled: Bool, revealed: Bool, zoomed: Bool) -> SelfRating? {
        guard !cancelled, revealed, !zoomed, [dx, dy, width].allSatisfy(\.isFinite), width > 0,
              abs(dx) > width * 0.25, abs(dx) > abs(dy) else { return nil }
        return dx > 0 ? .know : .again
    }
}
