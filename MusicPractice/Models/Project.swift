import Foundation

struct Project: Codable, Identifiable, Equatable {
    let id: UUID
    var name: String
    var mp3FileName: String
    var selections: [Selection]
    var sampleRate: Double
    var totalFrames: Int64
    var createdAt: Date
    var updatedAt: Date

    static let formatVersion = 1

    var duration: TimeInterval {
        Double(totalFrames) / sampleRate
    }

    init(
        id: UUID = UUID(),
        name: String,
        mp3FileName: String,
        sampleRate: Double = 44100,
        totalFrames: Int64 = 0
    ) {
        self.id = id
        self.name = name
        self.mp3FileName = mp3FileName
        self.selections = []
        self.sampleRate = sampleRate
        self.totalFrames = totalFrames
        self.createdAt = Date()
        self.updatedAt = Date()
    }
}
