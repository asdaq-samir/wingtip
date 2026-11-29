import Foundation
import Observation

/// The Airplane page's view model (AircraftView, MVVM): the stock types
/// the planner flies and the pilot's own airplanes from the gateway, each
/// fetch's failure said where its list is, never an empty list in its
/// place (an own airplane missing would read as none saved).
@MainActor
@Observable
public final class AirplanePickModel {
    public init() {}

    public private(set) var profiles: [AircraftProfile] = []
    public private(set) var own: [OwnAircraftRecord] = []
    /// The stock types' failure, under their list.
    public private(set) var problem: String?
    /// The pilot's own airplanes' failure, under Yours.
    public private(set) var ownProblem: String?

    public func loadProfiles() async {
        do { profiles = try await Planner.aircraftProfiles(); problem = nil } catch { problem = Problems.say("The airplane types could not be fetched", error) }
    }

    /// The pilot's own, signed in; none signed out (they are the gateway's).
    public func loadOwn(signedIn: Bool) async {
        guard signedIn else { own = []; ownProblem = nil; return }
        do {
            own = try await Gateway.aircraftRecords()
            ownProblem = nil
        } catch {
            ownProblem = Problems.say("Your airplanes could not be fetched", error)
        }
    }
}
