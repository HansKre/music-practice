import Foundation

struct Selection: Codable, Identifiable, Equatable {
    let id: UUID
    var name: String
    var startFrame: Int64
    var endFrame: Int64

    init(id: UUID = UUID(), name: String = "Untitled", startFrame: Int64, endFrame: Int64) {
        self.id = id
        self.name = name
        self.startFrame = startFrame
        self.endFrame = endFrame
    }

    var frameCount: Int64 {
        endFrame - startFrame
    }

    func startTime(sampleRate: Double) -> TimeInterval {
        Double(startFrame) / sampleRate
    }

    func endTime(sampleRate: Double) -> TimeInterval {
        Double(endFrame) / sampleRate
    }

    func duration(sampleRate: Double) -> TimeInterval {
        Double(frameCount) / sampleRate
    }
}
