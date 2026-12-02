import UIKit

// TEMPORARY CI diagnostic (MapButtonsTests.testZProbe), to be reverted.
// With `-uitest-hitprobe <file> <x,y>`, every two seconds for a minute,
// what answers at the point: UIKit's touch hit test and the accessibility
// hit test, from each window and from each of its top views (the root's
// and the sheet's presentation containers), appended to the file.
enum HitProbe {
    private static weak var window: UIWindow?
    private static weak var scene: UIWindowScene?

    static func start() {
        let args = CommandLine.arguments
        guard let at = args.firstIndex(of: "-uitest-hitprobe"), at + 2 < args.count else { return }
        let file = args[at + 1]
        let xy = args[at + 2].split(separator: ",").compactMap { Double($0) }
        guard xy.count == 2 else { return }
        let point = CGPoint(x: xy[0], y: xy[1])
        // The window, from its becoming key (no app-wide singleton).
        for name in [UIWindow.didBecomeKeyNotification, UIWindow.didBecomeVisibleNotification] {
            Task { @MainActor in
                for await note in NotificationCenter.default.notifications(named: name) {
                    if let seen = note.object as? UIWindow, seen.windowScene != nil { window = seen }
                }
            }
        }
        for name in [UIScene.willConnectNotification, UIScene.didActivateNotification] {
            Task { @MainActor in
                for await note in NotificationCenter.default.notifications(named: name) {
                    scene = note.object as? UIWindowScene ?? scene
                }
            }
        }
        for tick in 1...30 {
            DispatchQueue.main.asyncAfter(deadline: .now() + .seconds(2 * tick)) { append(probe(point, tick: tick), to: file) }
        }
    }

    private static func name(_ object: Any?) -> String {
        guard let object = object as? NSObject else { return "nil" }
        var text = String(describing: type(of: object))
        if let label = object.accessibilityLabel { text += " '\(label)'" }
        if let id = (object as? UIAccessibilityIdentification)?.accessibilityIdentifier, !id.isEmpty { text += " #\(id)" }
        return text + " \(object.accessibilityFrame)"
    }

    private static func axHit(_ view: UIView, _ point: CGPoint) -> Any? {
        let sel = NSSelectorFromString("_accessibilityHitTest:withEvent:")
        guard view.responds(to: sel) else { return "no _accessibilityHitTest" }
        typealias Call = @convention(c) (AnyObject, Selector, CGPoint, AnyObject?) -> AnyObject?
        return unsafeBitCast(view.method(for: sel), to: Call.self)(view, sel, view.convert(point, from: nil), nil)
    }

    private static func probe(_ point: CGPoint, tick: Int) -> String {
        var out = "== t+\(2 * tick)s at \(point)\n"
        let windows = (window?.windowScene ?? scene)?.windows ?? []
        for window in windows {
            out += "window \(type(of: window)) key=\(window.isKeyWindow) level=\(window.windowLevel.rawValue) hidden=\(window.isHidden)\n"
            out += "  touch hitTest: \(window.hitTest(point, with: nil).map { "\(type(of: $0))" } ?? "nil")\n"
            out += "  ax hit: \(name(axHit(window, point)))\n"
            for view in window.subviews {
                out += "  top view \(type(of: view)) \(view.frame) touch=\(view.hitTest(view.convert(point, from: nil), with: nil).map { "\(type(of: $0))" } ?? "nil") ax=\(name(axHit(view, point)))\n"
                for sub in view.subviews {
                    out += "    \(type(of: sub)) \(sub.frame) touch=\(sub.hitTest(sub.convert(point, from: nil), with: nil).map { "\(type(of: $0))" } ?? "nil") ax=\(name(axHit(sub, point)))\n"
                }
            }
        }
        return out
    }

    private static func append(_ text: String, to path: String) {
        let data = Data(text.utf8)
        if let handle = FileHandle(forWritingAtPath: path) {
            handle.seekToEndOfFile()
            handle.write(data)
            try? handle.close()
        } else {
            FileManager.default.createFile(atPath: path, contents: data)
        }
    }
}
