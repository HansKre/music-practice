import AVFoundation
import Combine

final class AudioEngine: ObservableObject {
    @Published var isPlaying = false
    @Published var currentFrame: Int64 = 0
    @Published var playbackSpeed: Float = 1.0

    private let engine = AVAudioEngine()
    private let playerNode = AVAudioPlayerNode()
    private let timePitch = AVAudioUnitTimePitch()

    private(set) var pcmBuffer: AVAudioPCMBuffer?
    private(set) var audioFile: AVAudioFile?
    private(set) var sampleRate: Double = 44100
    private(set) var totalFrames: Int64 = 0

    private var loopStartFrame: Int64?
    private var loopEndFrame: Int64?
    private var isLooping = false
    private var isPaused = false

    // Incremented on stop/setLoop to invalidate queued completion handlers
    private var playbackSession: Int = 0

    // Position tracking: segmentBaseFrame + playerTime.sampleTime
    // playerNode.stop() resets sampleTime to 0
    private var segmentBaseFrame: Int64 = 0
    // Length of the first scheduled segment (may differ from full loop length)
    private var firstSegmentFrameCount: Int64 = 0
    private var positionTimer: Timer?

    init() {
        setupAudioChain()
    }

    deinit {
        stopPositionTimer()
        engine.stop()
    }

    // MARK: - Setup

    private func setupAudioChain() {
        engine.attach(playerNode)
        engine.attach(timePitch)
    }

    // MARK: - Load

    func loadFile(url: URL) throws {
        stop()

        let audioFile = try AVAudioFile(forReading: url)
        sampleRate = audioFile.processingFormat.sampleRate
        totalFrames = Int64(audioFile.length)

        guard let buffer = AVAudioPCMBuffer(
            pcmFormat: audioFile.processingFormat,
            frameCapacity: AVAudioFrameCount(audioFile.length)
        ) else {
            throw AudioEngineError.bufferCreationFailed
        }

        try audioFile.read(into: buffer)
        pcmBuffer = buffer
        self.audioFile = audioFile

        engine.connect(playerNode, to: timePitch, format: audioFile.processingFormat)
        engine.connect(timePitch, to: engine.mainMixerNode, format: audioFile.processingFormat)

        try engine.start()
    }

    // MARK: - Playback

    func play() {
        guard pcmBuffer != nil, audioFile != nil else { return }

        if !engine.isRunning {
            try? engine.start()
        }

        if isPaused {
            // Resume from pause — just call play on the node
            playerNode.play()
            isPaused = false
            isPlaying = true
            startPositionTimer()
            return
        }

        // Fresh play from currentFrame
        var startFrame = currentFrame
        let endFrame = loopEndFrame ?? totalFrames

        // Reset to loop start if cursor is outside loop bounds
        if isLooping, let loopStart = loopStartFrame, let loopEnd = loopEndFrame {
            if startFrame < loopStart || startFrame >= loopEnd {
                startFrame = loopStart
                currentFrame = loopStart
            }
        }

        let frameCount = max(0, endFrame - startFrame)
        guard frameCount > 0 else { return }

        playerNode.stop()
        scheduleAndPlay(from: startFrame, frameCount: AVAudioFrameCount(frameCount))
    }

    func pause() {
        guard isPlaying else { return }
        snapshotPosition()
        playerNode.pause()
        isPaused = true
        isPlaying = false
        stopPositionTimer()
    }

    func stop() {
        playbackSession += 1
        playerNode.stop()
        isPaused = false
        isPlaying = false
        stopPositionTimer()
        currentFrame = loopStartFrame ?? 0
    }

    func togglePlayPause() {
        if isPlaying {
            pause()
        } else {
            play()
        }
    }

    func restart() {
        stop()
        play()
    }

    func seek(toFrame frame: Int64) {
        let wasPlaying = isPlaying
        playerNode.stop()
        isPaused = false
        currentFrame = clampFrame(frame)

        if wasPlaying {
            let endFrame = loopEndFrame ?? totalFrames
            let remaining = max(0, endFrame - currentFrame)
            guard remaining > 0 else { return }
            scheduleAndPlay(from: currentFrame, frameCount: AVAudioFrameCount(remaining))
        }
    }

    // MARK: - Speed

    func setSpeed(_ speed: Float) {
        let clamped = min(max(speed, 0.25), 1.0)
        playbackSpeed = clamped
        timePitch.rate = clamped
        timePitch.pitch = 0
    }

    // MARK: - Looping

    func setLoop(startFrame: Int64?, endFrame: Int64?) {
        loopStartFrame = startFrame
        loopEndFrame = endFrame
        isLooping = startFrame != nil && endFrame != nil

        if isLooping, let start = startFrame {
            currentFrame = start
        }

        if isPlaying || isPaused {
            playerNode.stop()
            isPaused = false
            if isLooping, let start = startFrame, let end = endFrame {
                let count = AVAudioFrameCount(end - start)
                guard count > 0 else { return }
                scheduleAndPlay(from: start, frameCount: count)
            } else {
                isPlaying = false
                stopPositionTimer()
            }
        }
    }

    func clearLoop() {
        setLoop(startFrame: nil, endFrame: nil)
    }

    /// Update loop boundaries without restarting playback.
    /// If the playhead is past the new end, seeks to the new start.
    func updateLoopBounds(startFrame: Int64, endFrame: Int64) {
        guard endFrame > startFrame else { return }
        loopStartFrame = startFrame
        loopEndFrame = endFrame
        isLooping = true

        if isPlaying, currentFrame >= endFrame {
            seek(toFrame: startFrame)
        }
    }

    // MARK: - Private

    private func scheduleAndPlay(from startFrame: Int64, frameCount: AVAudioFrameCount) {
        guard let audioFile = audioFile else { return }

        let clampedStart = clampFrame(startFrame)
        let availableFrames = AVAudioFrameCount(totalFrames - clampedStart)
        let actualCount = min(frameCount, availableFrames)
        guard actualCount > 0 else { return }

        playbackSession += 1
        let session = playbackSession

        segmentBaseFrame = clampedStart
        firstSegmentFrameCount = Int64(actualCount)
        currentFrame = clampedStart

        if isLooping, let loopStart = loopStartFrame, let loopEnd = loopEndFrame {
            // Schedule the first segment (may be partial if starting mid-loop)
            playerNode.scheduleSegment(
                audioFile,
                startingFrame: AVAudioFramePosition(clampedStart),
                frameCount: actualCount,
                at: nil,
                completionCallbackType: .dataConsumed
            ) { [weak self] _ in
                DispatchQueue.main.async {
                    self?.onLoopSegmentConsumed(session: session)
                }
            }

            // Pre-schedule one full loop iteration ahead for gapless playback
            let loopLength = AVAudioFrameCount(loopEnd - loopStart)
            if loopLength > 0 {
                playerNode.scheduleSegment(
                    audioFile,
                    startingFrame: AVAudioFramePosition(loopStart),
                    frameCount: loopLength,
                    at: nil,
                    completionCallbackType: .dataConsumed
                ) { [weak self] _ in
                    DispatchQueue.main.async {
                        self?.onLoopSegmentConsumed(session: session)
                    }
                }
            }
        } else {
            // Non-looping: use .dataPlayedBack for accurate end detection
            playerNode.scheduleSegment(
                audioFile,
                startingFrame: AVAudioFramePosition(clampedStart),
                frameCount: actualCount,
                at: nil,
                completionCallbackType: .dataPlayedBack
            ) { [weak self] _ in
                DispatchQueue.main.async {
                    self?.onPlaybackFinished(session: session)
                }
            }
        }

        playerNode.play()
        isPaused = false
        isPlaying = true
        startPositionTimer()
    }

    /// Handles loop segment consumption: schedules the next iteration to keep one always queued ahead.
    /// Guards on session + isLooping (not isPlaying) so pre-queued segments survive pause/resume.
    private func onLoopSegmentConsumed(session: Int) {
        guard session == playbackSession, isLooping,
              let loopStart = loopStartFrame, let loopEnd = loopEndFrame,
              let audioFile = audioFile else { return }

        let loopLength = AVAudioFrameCount(loopEnd - loopStart)
        guard loopLength > 0 else { return }

        playerNode.scheduleSegment(
            audioFile,
            startingFrame: AVAudioFramePosition(loopStart),
            frameCount: loopLength,
            at: nil,
            completionCallbackType: .dataConsumed
        ) { [weak self] _ in
            DispatchQueue.main.async {
                self?.onLoopSegmentConsumed(session: session)
            }
        }
    }

    /// Handles non-looping playback end.
    private func onPlaybackFinished(session: Int) {
        guard session == playbackSession else { return }
        currentFrame = loopEndFrame ?? totalFrames
        isPlaying = false
        isPaused = false
        stopPositionTimer()
    }

    private func clampFrame(_ frame: Int64) -> Int64 {
        max(0, min(frame, totalFrames))
    }

    /// Read current position from the audio node
    private func snapshotPosition() {
        guard let nodeTime = playerNode.lastRenderTime,
              nodeTime.isSampleTimeValid,
              let playerTime = playerNode.playerTime(forNodeTime: nodeTime) else {
            return
        }
        let sampleTime = max(0, Int64(playerTime.sampleTime))
        currentFrame = computeCurrentFrame(sampleTime: sampleTime)
    }

    // MARK: - Position timer

    private func startPositionTimer() {
        stopPositionTimer()

        let timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            self?.updateCurrentFrame()
        }
        RunLoop.main.add(timer, forMode: .common)
        positionTimer = timer
    }

    private func stopPositionTimer() {
        positionTimer?.invalidate()
        positionTimer = nil
    }

    private func updateCurrentFrame() {
        guard isPlaying else { return }

        guard let nodeTime = playerNode.lastRenderTime,
              nodeTime.isSampleTimeValid,
              let playerTime = playerNode.playerTime(forNodeTime: nodeTime) else {
            return
        }

        let sampleTime = max(0, Int64(playerTime.sampleTime))
        currentFrame = computeCurrentFrame(sampleTime: sampleTime)
    }

    /// Computes the current frame position from accumulated sampleTime.
    /// For looping playback, uses modular arithmetic to wrap within loop bounds.
    private func computeCurrentFrame(sampleTime: Int64) -> Int64 {
        if isLooping, let loopStart = loopStartFrame, let loopEnd = loopEndFrame {
            if sampleTime < firstSegmentFrameCount {
                // Still in the first (potentially partial) segment
                return clampFrame(segmentBaseFrame + sampleTime)
            } else {
                // In a subsequent full-loop iteration
                let loopLength = loopEnd - loopStart
                guard loopLength > 0 else { return loopStart }
                let elapsed = sampleTime - firstSegmentFrameCount
                return loopStart + (elapsed % loopLength)
            }
        } else {
            return clampFrame(segmentBaseFrame + sampleTime)
        }
    }
}

enum AudioEngineError: Error, LocalizedError {
    case bufferCreationFailed

    var errorDescription: String? {
        switch self {
        case .bufferCreationFailed:
            return "Failed to create audio buffer"
        }
    }
}
