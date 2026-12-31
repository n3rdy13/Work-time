import ActivityKit
import Foundation

struct WorkActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var day: OpenDay
        /// A second card is scheduled to take over before Apple's 8-hour limit.
        var hasFollowUp = false
    }

    /// When this card appears (later than now for a scheduled one).
    var beginsAt: Date
}
