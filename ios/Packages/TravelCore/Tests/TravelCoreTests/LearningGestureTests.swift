import Testing
@testable import TravelCore

@Test func learningSwipeRequiresReleasedHorizontalIntentAndRevealedUnzoomedCard() {
    #expect(LearningSwipe.rating(dx: 101, dy: 8, width: 400, cancelled: false, revealed: true, zoomed: false) == .know)
    #expect(LearningSwipe.rating(dx: -101, dy: 8, width: 400, cancelled: false, revealed: true, zoomed: false) == .again)
    #expect(LearningSwipe.rating(dx: 100, dy: 8, width: 400, cancelled: false, revealed: true, zoomed: false) == nil)
    #expect(LearningSwipe.rating(dx: 200, dy: 210, width: 400, cancelled: false, revealed: true, zoomed: false) == nil)
    #expect(LearningSwipe.rating(dx: 200, dy: 0, width: 400, cancelled: true, revealed: true, zoomed: false) == nil)
    #expect(LearningSwipe.rating(dx: 200, dy: 0, width: 400, cancelled: false, revealed: false, zoomed: false) == nil)
    #expect(LearningSwipe.rating(dx: 200, dy: 0, width: 400, cancelled: false, revealed: true, zoomed: true) == nil)
    #expect(LearningSwipe.rating(dx: .infinity, dy: 0, width: 400, cancelled: false, revealed: true, zoomed: false) == nil)
}
