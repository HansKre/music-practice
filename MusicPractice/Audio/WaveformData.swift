import AVFoundation
import Foundation

struct WaveformBin {
    let minAmplitude: Float
    let maxAmplitude: Float
}

final class WaveformData: ObservableObject {
    @Published var bins: [WaveformBin] = []
    @Published var isLoading = false

    private(set) var sampleRate: Double = 44100
    private(set) var totalFrames: Int64 = 0

    private static let pyramidLevels = [2000, 4000, 8000, 16000, 32000, 64000]
    private var pyramid: [Int: [WaveformBin]] = [:]

    func load(from buffer: AVAudioPCMBuffer, binsCount: Int = 2000) {
        isLoading = true
        let totalFrames = Int64(buffer.frameLength)
        self.sampleRate = buffer.format.sampleRate
        self.totalFrames = totalFrames

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var pyramidResult: [Int: [WaveformBin]] = [:]
            for level in Self.pyramidLevels {
                pyramidResult[level] = Self.extractBinsFromBuffer(buffer, count: level)
            }
            let baseBins = pyramidResult[binsCount] ?? Self.extractBinsFromBuffer(buffer, count: binsCount)
            DispatchQueue.main.async {
                self?.pyramid = pyramidResult
                self?.bins = baseBins
                self?.isLoading = false
            }
        }
    }

    func binsForZoom(_ zoomLevel: CGFloat, baseWidth: CGFloat) -> [WaveformBin] {
        let targetBins = Int(baseWidth * zoomLevel)
        let level = Self.pyramidLevels.first(where: { $0 >= targetBins })
            ?? Self.pyramidLevels.last!
        return pyramid[level] ?? bins
    }

    // MARK: - Extraction

    private static func extractBinsFromBuffer(_ buffer: AVAudioPCMBuffer, count: Int) -> [WaveformBin] {
        let frameCount = Int(buffer.frameLength)
        guard frameCount > 0, let channelData = buffer.floatChannelData else { return [] }

        let channelCount = Int(buffer.format.channelCount)
        let framesPerBin = max(1, frameCount / count)
        let actualBinCount = (frameCount + framesPerBin - 1) / framesPerBin

        var bins: [WaveformBin] = []
        bins.reserveCapacity(actualBinCount)

        for binIndex in 0..<actualBinCount {
            let startSample = binIndex * framesPerBin
            let endSample = min(startSample + framesPerBin, frameCount)

            var minVal: Float = 0
            var maxVal: Float = 0

            for channel in 0..<channelCount {
                let samples = channelData[channel]
                for i in startSample..<endSample {
                    let sample = samples[i]
                    minVal = min(minVal, sample)
                    maxVal = max(maxVal, sample)
                }
            }

            // Average across channels
            if channelCount > 1 {
                minVal /= Float(channelCount)
                maxVal /= Float(channelCount)
            }

            bins.append(WaveformBin(minAmplitude: minVal, maxAmplitude: maxVal))
        }

        return bins
    }
}
