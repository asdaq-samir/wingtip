import Foundation
import FoundationModels
import WingtipKit

/// One tool for the engine's own rules the phones may ask (PhoneRules,
/// generated from the contract's "x-phones" marks; decision 0065): the
/// model names a rule and gives its input as a JSON object, the engine on
/// the phone answers, and the answer goes back with its source. The model
/// never works a figure out: it passes the engine's answer on. A rule not
/// on the list, or an input the rule's schema or the engine refuses, comes
/// back as why, for the model to say.
nonisolated enum EngineRuleCall {
    /// The rule's answer as one figure: its words are the engine's JSON,
    /// its chip's source the rule and where its figures come from.
    static func figure(rule name: String, input text: String) throws -> AskFigure {
        guard let rule = PhoneRules.all.first(where: { $0.name == name }) else {
            let names = PhoneRules.all.map(\.name).joined(separator: ", ")
            throw AskRefused(why: "\(name) is not a rule this assistant may ask. The rules are: \(names).")
        }
        guard let object = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any] else {
            throw AskRefused(why: "The input of \(name) must be a JSON object, as its schema says: \(rule.schema)")
        }
        let required = (try? JSONSerialization.jsonObject(with: Data(rule.schema.utf8)) as? [String: Any])?["required"] as? [String] ?? []
        let missing = required.filter { object[$0] == nil || object[$0] is NSNull }
        guard missing.isEmpty else {
            throw AskRefused(why: "The input of \(name) lacks \(missing.joined(separator: ", ")); its schema: \(rule.schema)")
        }
        let input = object.mapValues { $0 is NSNull ? nil : $0 }
        let answer = try Engine.callJSON(name, input)
        let data = try JSONSerialization.data(withJSONObject: answer, options: [.fragmentsAllowed, .sortedKeys])
        return AskFigure(id: "rule:\(name)", label: name, said: String(decoding: data, as: UTF8.self), from: "the engine's \(name) rule. \(rule.purpose)")
    }

    /// What the model is told the tool is: each rule with its purpose and input.
    static var description: String {
        "Asks one rule of the engine and hands back its answer with its source; never work a figure out yourself. Give the rule's name and its input as a JSON object. The rules:\n"
            + PhoneRules.all.map { "- \($0.name): \($0.purpose) Input schema: \($0.schema)" }.joined(separator: "\n")
    }
}

nonisolated struct EngineRuleTool: Tool {
    let name = "engineRule"
    let description = EngineRuleCall.description
    let log: FigureLog

    @Generable
    nonisolated struct Arguments {
        @Guide(description: "The rule's name, one of those listed.")
        var rule: String
        @Guide(description: "The rule's input as a JSON object, as its schema says.")
        var input: String
    }

    func call(arguments: Arguments) async throws -> String {
        OnDeviceTools.run(name, log: log) { [try EngineRuleCall.figure(rule: arguments.rule, input: arguments.input)] }
    }
}
