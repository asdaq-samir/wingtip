import Foundation
import Observation

/// A step the pilot can take back, offered for a moment after it is made
/// (the web's per-edit Undo toast, e401f646d): what it took away in the
/// UndoManager's own words ("KMSN removed", "Route cleared", "Route
/// replaced"), each offer its own so the same words twice are two. The
/// step is in the plan's one history (Plan.undoManager), every window's.
public struct UndoOffer: Equatable, Identifiable, Sendable {
    public let id: UUID
    public let words: String

    public init(_ words: String, id: UUID = UUID()) {
        self.id = id
        self.words = words
    }

    /// How long it stays in sight before it goes by itself: long enough to
    /// read and reach, as Mail's and Photos' undo offers stay; shake, ⌘Z
    /// and the Edit menu still take the step back after it has gone.
    public static let shown: Duration = .seconds(6)
}

/// The UndoManagers' changes made observable: Foundation says each one in
/// a notification (a group closed, an undo or a redo done), which SwiftUI
/// does not watch by itself. A count the bar's Undo reads, bumped on each.
@MainActor
@Observable
public final class UndoWatch {
    public static let shared = UndoWatch()
    public private(set) var changes = 0
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    /// The main queue on a phone; on Linux the poster's own thread, the
    /// main one in a test, where a post to the main queue from it waits on
    /// itself.
    #if os(Linux)
    private static let queue: OperationQueue? = nil
    #else
    private static let queue: OperationQueue? = .main
    #endif

    private init() {
        let names: [Notification.Name] = [.NSUndoManagerDidCloseUndoGroup, .NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange]
        observers = names.map { name in
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: Self.queue) { _ in
                MainActor.assumeIsolated { UndoWatch.shared.changed() }
            }
        }
    }

    /// Also after `removeAllActions`, which Foundation says nothing of.
    public func changed() { changes &+= 1 }
}

extension UndoManager {
    /// `action` registered as the undo of the change just made, named for
    /// the Edit menu and the bar's Undo ("Undo Delete Flight").
    @MainActor
    public func register<Target: AnyObject>(_ target: Target, named name: String, _ action: @escaping @MainActor (Target) -> Void) {
        registerUndo(withTarget: target) { target in MainActor.assumeIsolated { action(target) } }
        setActionName(name)
    }

    /// A step of `history` (the plan's route history) taken back and
    /// forward from this window's own manager: its Undo undoes the
    /// history's latest step, whichever window made it, and registers the
    /// Redo, which redoes it there, as a step registered inside an undo
    /// is its redo. Nothing where the history has no step to take.
    @MainActor
    public func forward(to history: UndoManager, named name: String) {
        registerUndo(withTarget: history) { [weak self] history in
            MainActor.assumeIsolated {
                if self?.isRedoing == true {
                    if history.canRedo { history.redo() }
                } else if history.canUndo {
                    history.undo()
                }
                self?.forward(to: history, named: name)
            }
        }
        setActionName(name)
    }

    /// The undo steps for `target` dropped: its deletes sent, its list left.
    @MainActor
    public func forget(_ target: AnyObject) {
        removeAllActions(withTarget: target)
        UndoWatch.shared.changed()
    }
}

#if os(Linux)
extension Notification.Name {
    public static let NSUndoManagerDidCloseUndoGroup = Notification.Name("NSUndoManagerDidCloseUndoGroupNotification")
    public static let NSUndoManagerDidUndoChange = Notification.Name("NSUndoManagerDidUndoChangeNotification")
    public static let NSUndoManagerDidRedoChange = Notification.Name("NSUndoManagerDidRedoChangeNotification")
}

/// Foundation's UndoManager, which Linux's Foundation lacks: its stacks
/// as Apple's works them (a step registered while undoing is the redo,
/// one registered otherwise clears the redos), for the plan's history in a
/// test. The app's is Apple's own.
open class UndoManager: @unchecked Sendable {
    private struct Step {
        public weak var target: AnyObject?
        public let name: String
        public let run: (AnyObject) -> Void
    }

    private var undos: [Step] = []
    private var redos: [Step] = []
    private var name = ""
    public private(set) var isUndoing = false
    public private(set) var isRedoing = false
    public var levelsOfUndo = 0
    /// Apple's groups each run loop's steps by itself; a test groups its own.
    public var groupsByEvent = true
    private var grouping = 0

    public init() {}

    /// A group's steps are one undo here as on Apple's: each its own step,
    /// as the models register one each.
    public func beginUndoGrouping() { grouping += 1 }

    public func endUndoGrouping() {
        grouping = max(0, grouping - 1)
        NotificationCenter.default.post(name: .NSUndoManagerDidCloseUndoGroup, object: self)
    }

    public var canUndo: Bool { !undos.isEmpty }
    public var canRedo: Bool { !redos.isEmpty }
    public var undoActionName: String { undos.last?.name ?? "" }
    public var redoActionName: String { redos.last?.name ?? "" }

    public func registerUndo<Target: AnyObject>(withTarget target: Target, handler: @escaping (Target) -> Void) {
        let step = Step(target: target, name: "", run: { handler($0 as! Target) })
        if isUndoing {
            redos.append(step)
        } else {
            if !isRedoing { redos.removeAll() }
            undos.append(step)
            if levelsOfUndo > 0, undos.count > levelsOfUndo { undos.removeFirst(undos.count - levelsOfUndo) }
        }
        NotificationCenter.default.post(name: .NSUndoManagerDidCloseUndoGroup, object: self)
    }

    public func setActionName(_ actionName: String) {
        if isUndoing, let last = redos.popLast() {
            redos.append(Step(target: last.target, name: actionName, run: last.run))
        } else if let last = undos.popLast() {
            undos.append(Step(target: last.target, name: actionName, run: last.run))
        }
    }

    public func undo() {
        guard let step = undos.popLast() else { return }
        isUndoing = true
        if let target = step.target { step.run(target) }
        isUndoing = false
        NotificationCenter.default.post(name: .NSUndoManagerDidUndoChange, object: self)
    }

    public func redo() {
        guard let step = redos.popLast() else { return }
        isRedoing = true
        if let target = step.target { step.run(target) }
        isRedoing = false
        NotificationCenter.default.post(name: .NSUndoManagerDidRedoChange, object: self)
    }

    public func removeAllActions() {
        undos.removeAll()
        redos.removeAll()
    }

    public func removeAllActions(withTarget target: AnyObject) {
        undos.removeAll { $0.target === target }
        redos.removeAll { $0.target === target }
    }
}
#endif
