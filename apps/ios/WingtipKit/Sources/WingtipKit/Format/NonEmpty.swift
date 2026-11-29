import Foundation

public extension String {
    /// Nil for an empty string, for a "—" in its place.
    nonisolated var nonEmpty: String? { isEmpty ? nil : self }
}

public nonisolated extension Array {
    /// The element at `index`, nil past either end.
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
