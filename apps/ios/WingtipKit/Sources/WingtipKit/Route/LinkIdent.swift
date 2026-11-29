import Foundation

/// An ident as a link gives one (Links.ident): letters and digits, eight
/// at most, upper case; nil for anything else.
public nonisolated enum LinkIdent {
    public static func of(_ raw: String?) -> String? {
        let text = raw?.trimmingCharacters(in: .whitespaces).uppercased() ?? ""
        guard !text.isEmpty, text.count <= 8, text.allSatisfy({ $0.isLetter || $0.isNumber }) else { return nil }
        return text
    }
}
