import Foundation
import WingtipKit

extension Planner {
    /// A picture's bytes, or the planner's answer why not: the pictures'
    /// own pipeline's (PictureCache, Nuke's, the app's), so a picture
    /// cached is not asked again.
    static func picture(_ path: String) async throws -> Data {
        try await PictureCache.data(path)
    }
}
