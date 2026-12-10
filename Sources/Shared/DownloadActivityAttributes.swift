import ActivityKit
import Foundation

struct SteamDownloadActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var completedBytes: Int64
        var totalBytes: Int64
        var progress: Double
        var status: String
    }

    var appID: UInt32
    var gameName: String
}
