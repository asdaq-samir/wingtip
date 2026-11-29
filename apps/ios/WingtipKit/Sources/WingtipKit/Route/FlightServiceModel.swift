import Foundation
import Observation

/// Filing with Flight Service's view model (FlightServiceView, MVVM):
/// whether the gateway has filing connected, the reference a filed plan
/// came back with, the standard briefing, and each failure said where it
/// happened -- a status that couldn't be asked is said, never read as
/// "not connected".
@MainActor
@Observable
public final class FlightServiceModel {
    public init() {}

    public private(set) var status: FlightServiceStatus?
    public private(set) var statusProblem: String?
    public private(set) var reference: String?
    public private(set) var briefing: String?
    public private(set) var problem: String?
    public private(set) var sending = false

    /// Whether filing is connected on the gateway.
    public func load() async {
        do {
            status = try await Gateway.flightService()
            statusProblem = nil
        } catch {
            statusProblem = Problems.say("Whether filing is connected here could not be checked", error)
        }
    }

    public func file(_ request: FlightPlanFilingRequest) async {
        sending = true
        defer { sending = false }
        do { reference = try await Gateway.file(request); problem = nil } catch { problem = Problems.say("The flight plan could not be filed", error) }
    }

    public func brief(_ request: FlightPlanFilingRequest) async {
        sending = true
        defer { sending = false }
        do { briefing = try await Gateway.standardBriefing(request); problem = nil } catch { problem = Problems.say("The briefing could not be fetched", error) }
    }
}
