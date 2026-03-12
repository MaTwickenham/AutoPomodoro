import Foundation
import SwiftData

@Model
final class FocusSession {
    enum TriggerType: String, Codable, CaseIterable {
        case auto = "Auto"
        case manual = "Manual"
    }

    var id: UUID
    var startTime: Date
    var endTime: Date
    var duration: TimeInterval
    var triggerType: String

    init(
        startTime: Date,
        endTime: Date,
        duration: TimeInterval,
        triggerType: TriggerType
    ) {
        self.id = UUID()
        self.startTime = startTime
        self.endTime = endTime
        self.duration = duration
        self.triggerType = triggerType.rawValue
    }
}
