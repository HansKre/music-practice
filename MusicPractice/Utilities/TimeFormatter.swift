import Foundation

enum TimeFormatter {
    static func format(_ seconds: TimeInterval) -> String {
        let totalSeconds = Int(seconds)
        let minutes = totalSeconds / 60
        let secs = totalSeconds % 60
        let ms = Int((seconds - Double(totalSeconds)) * 100)
        return String(format: "%d:%02d.%02d", minutes, secs, ms)
    }

    static func formatShort(_ seconds: TimeInterval) -> String {
        let totalSeconds = Int(seconds)
        let minutes = totalSeconds / 60
        let secs = totalSeconds % 60
        return String(format: "%d:%02d", minutes, secs)
    }
}
