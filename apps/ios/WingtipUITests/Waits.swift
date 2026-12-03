import XCTest

/// XCTest's waits check their element first a second after they start
/// (each "Waiting 20.0s for … to exist" in a result bundle's activities is
/// followed by its first check 1.0 s later), so a wait for what is already
/// on screen cost a second, and the shards ran 100 to 300 of them each
/// (run 46494668460's iPad bundles). These look once at once and wait,
/// with the same timeout, only when that look is not enough.
extension XCUIElement {
    /// `waitForExistence(timeout:)`, answered at once when it is there.
    @MainActor
    func appears(timeout: TimeInterval) -> Bool {
        exists || waitForExistence(timeout: timeout)
    }

    /// `waitForNonExistence(timeout:)`, answered at once when it is gone.
    @MainActor
    func disappears(timeout: TimeInterval) -> Bool {
        !exists || waitForNonExistence(timeout: timeout)
    }

    /// Hittable within the timeout, by XCTest's own wait on `isHittable`,
    /// answered at once when it already is. A single read right after a
    /// screen settles could say no for a moment though the element was in
    /// reach: MapButtonsTests' Map button, CI runs 46989096139 and
    /// 46995866344, where XCTest's own hit test at its centre, read just
    /// after, gave the button and a tap there opened its card. Covered for
    /// real, it never becomes hittable and still fails.
    @MainActor
    func becomesHittable(timeout: TimeInterval) -> Bool {
        isHittable || XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "isHittable == true"), object: self)],
                                       timeout: timeout) == .completed
    }

    /// Holding the keyboard's focus within the timeout, by XCTest's own wait
    /// on `hasKeyboardFocus`, answered at once when it already does: a field
    /// tapped while its card was still settling took no focus, and typing at
    /// once failed "Neither element nor any descendant has keyboard focus"
    /// (CardScrollTests, run 47017001027 iPhone-1). A field that cannot take
    /// focus never does and still fails.
    @MainActor
    func takesFocus(timeout: TimeInterval) -> Bool {
        (value(forKey: "hasKeyboardFocus") as? Bool) == true
            || XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "hasKeyboardFocus == true"), object: self)],
                                timeout: timeout) == .completed
    }

    /// Whether the element comes to be in reach, or out of it, in time:
    /// looked at four times a second on the main actor, as XCUIElement is.
    @MainActor
    func waitForHittable(_ hittable: Bool, timeout: TimeInterval) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if (exists && isHittable) == hittable { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        return (exists && isHittable) == hittable
    }
}
