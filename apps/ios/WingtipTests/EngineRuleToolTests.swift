import Foundation
import FoundationModels
import Testing
@testable import Wingtip
import WingtipKit

/// The one generic tool for the engine's rules marked for the phones
/// (EngineRuleTool): the engine's own answer with its source, and a clear
/// refusal for a rule not listed or an input that is not right.
struct EngineRuleToolTests {
    @Test func aListedRuleIsAnsweredByTheEngineWithItsSource() async throws {
        let log = FigureLog()
        let tool = EngineRuleTool(log: log)
        let said = try await tool.call(arguments: .init(GeneratedContent(properties: ["rule": "reserve_min", "input": #"{"ifr":false,"night":true}"#])))
        #expect(said == "[rule:reserve_min] reserve_min: 45")
        #expect(log.figures.first?.source.text.contains("14 CFR 91.151") == true)
    }

    @Test func aRuleNotOnTheListIsRefusedWithTheList() {
        #expect(throws: AskRefused.self) { try EngineRuleCall.figure(rule: "distance_nm", input: "{}") }
        do { _ = try EngineRuleCall.figure(rule: "nope", input: "{}") } catch {
            #expect(Problems.refusal(error, otherwise: "").contains("reserve_min"))
        }
    }

    @Test func aBadInputIsRefused() {
        #expect(throws: AskRefused.self) { try EngineRuleCall.figure(rule: "reserve_min", input: "not json") }
        #expect(throws: AskRefused.self) { try EngineRuleCall.figure(rule: "airspace_entry_rules", input: "{}") }
    }

    @Test func theToolNamesEveryMarkedRule() {
        for rule in PhoneRules.all { #expect(EngineRuleCall.description.contains(rule.name)) }
        #expect(PhoneRules.all.count == 10)
    }
}
