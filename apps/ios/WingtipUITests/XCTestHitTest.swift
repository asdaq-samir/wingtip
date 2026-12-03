import XCTest

/// What XCTest's own hit test answers at a point, for a failure's
/// attachment alone (MapButtonsTests.attachWhatCovers). XCTest has no
/// public call for it: isHittable says only yes or no. These are its
/// private calls, each asked only if it answers to it, so a later Xcode
/// without them gives a line saying so, never a crash or a failure:
/// the element snapshot's own hit point (`hitPoint:`), and the device's
/// accessibility client's `hitTestElement:withPoint:error:`, the system
/// accessibility hit test that VoiceOver's finger also takes. The element
/// it gives is named by finding it in the app's snapshot.
@MainActor
enum XCTestHitTest {
    /// The element's snapshot as XCTest computes its hit point.
    static func hitPoint(of element: XCUIElement) -> String {
        guard let snapshot = try? element.snapshot() as AnyObject else { return "no snapshot of the element" }
        var out = ["visibleFrame", "suggestedHitpoints"].filter { snapshot.responds(to: NSSelectorFromString($0)) }
            .map { "\($0): \(String(describing: snapshot.value(forKey: $0)))" }
        let ask = NSSelectorFromString("hitPoint:")
        if snapshot.responds(to: ask) {
            typealias Call = @convention(c) (AnyObject, Selector, UnsafeMutablePointer<NSError?>?) -> AnyObject?
            var error: NSError?
            let result = unsafeBitCast(snapshot.method(for: ask), to: Call.self)(snapshot, ask, &error)
            out.append("hitPoint: \(String(describing: result?.value(forKey: "hitPoint"))), hittable \(String(describing: result?.value(forKey: "isHittable"))), error \(String(describing: error))")
        } else {
            out.append("no hitPoint: on \(type(of: snapshot))")
        }
        return out.joined(separator: "\n")
    }

    /// The element XCTest's accessibility hit test gives at a point, named
    /// by its place in the app's snapshot.
    static func element(at point: CGPoint, in app: XCUIApplication) -> String {
        let device = XCUIDevice.shared as NSObject
        let ask = NSSelectorFromString("hitTestElement:withPoint:error:")
        guard device.responds(to: NSSelectorFromString("accessibilityInterface")),
              let client = device.value(forKey: "accessibilityInterface") as? NSObject, client.responds(to: ask) else {
            return "no hit test in this XCTest"
        }
        guard let root = try? app.snapshot(), let rootElement = (root as AnyObject).value(forKey: "accessibilityElement") as AnyObject? else {
            return "no snapshot of the app"
        }
        typealias Call = @convention(c) (AnyObject, Selector, AnyObject, CGPoint, UnsafeMutablePointer<NSError?>?) -> AnyObject?
        var error: NSError?
        guard let hit = unsafeBitCast(client.method(for: ask), to: Call.self)(client, ask, rootElement, point, &error) as? NSObject else {
            return "the hit test at \(point) gave nothing, error \(String(describing: error))"
        }
        var path: [String] = []
        let named = find(hit, in: root, path: &path)
        return "the hit test at \(point) gave \(hit)\n" + (named ? "which is: " + path.joined(separator: " > ") : "which is no element of the app's snapshot")
    }

    private static func find(_ hit: NSObject, in snapshot: any XCUIElementSnapshot, path: inout [String]) -> Bool {
        let here = "\(snapshot.elementType.rawValue) '\(snapshot.identifier)' '\(snapshot.label)' \(snapshot.frame)"
        path.append(here)
        if let element = (snapshot as AnyObject).value(forKey: "accessibilityElement") as? NSObject, element.isEqual(hit) { return true }
        for child in snapshot.children where find(hit, in: child, path: &path) { return true }
        path.removeLast()
        return false
    }
}
