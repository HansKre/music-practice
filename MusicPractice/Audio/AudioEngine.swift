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

    // Tracks scheduled segment generation to ignore stale completion handlers
    private var scheduleGeneration: Int = 0

    // Position tracking: segmentBaseFrame + playerTime.sampleTime
    // playerNode.stop() resets sampleTime to 0
    private var segmentBaseFrame: Int64 = 0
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

    private func scheduleAndPlay(from startFrame: Int64, frameCount: AVAudioFrameCount, isLoopRestart: Bool = false) {
        guard let audioFile = audioFile else { return }

        let clampedStart = clampFrame(startFrame)
        let availableFrames = AVAudioFrameCount(totalFrames - clampedStart)
        let actualCount = min(frameCount, availableFrames)
        guard actualCount > 0 else { return }

        scheduleGeneration += 1
        let capturedGeneration = scheduleGeneration

        playerNode.scheduleSegment(
            audioFile,
            startingFrame: AVAudioFramePosition(clampedStart),
            frameCount: actualCount,
            at: nil,
            completionCallbackType: .dataPlayedBack
        ) { [weak self] _ in
            DispatchQueue.main.async {
                self?.onSegmentComplete(generation: capturedGeneration)
            }
        }

        segmentBaseFrame = clampedStart
        if !isLoopRestart {
            currentFrame = clampedStart
        }

        playerNode.play()
        isPaused = false
        isPlaying = true
        startPositionTimer()
    }

    private func onSegmentComplete(generation: Int) {
        // Ignore stale completion handlers from previous segments
        guard generation == scheduleGeneration else { return }

        guard isPlaying, isLooping,
              let start = loopStartFrame, let end = loopEndFrame else {
            isPlaying = false
            isPaused = false
            stopPositionTimer()
            return
        }

        let frameCount = AVAudioFrameCount(end - start)
        guard frameCount > 0 else { return }

        // With .dataPlayedBack, the timer has already advanced currentFrame to `end`
        // naturally via min(computed, end). Just restart the loop.
        playerNode.stop()
        scheduleAndPlay(from: start, frameCount: frameCount, isLoopRestart: true)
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
        let computed = segmentBaseFrame + sampleTime
        currentFrame = clampFrame(computed)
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
        let computed = segmentBaseFrame + sampleTime

        if isLooping, let end = loopEndFrame {
            currentFrame = min(computed, end)
        } else {
            currentFrame = clampFrame(computed)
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
