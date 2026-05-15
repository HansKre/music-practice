import SwiftUI

struct PlaybackControls: View {
    @ObservedObject var engine: AudioEngine
    let sampleRate: Double
    let totalFrames: Int64

    var body: some View {
        VStack(spacing: 8) {
            TransportBar(
                currentFrame: engine.currentFrame,
                totalFrames: totalFrames,
                sampleRate: sampleRate
            )

            HStack(spacing: 16) {
                PlayPauseButton(isPlaying: engine.isPlaying) {
                    engine.togglePlayPause()
                }

                StopButton {
                    engine.stop()
                }

                Divider()
                    .frame(height: 24)

                SpeedControl(speed: engine.playbackSpeed) { newSpeed in
                    engine.setSpeed(newSpeed)
                }

                Spacer()

                NudgeControls(
                    sampleRate: sampleRate,
                    onNudge: { frameDelta in
                        engine.seek(toFrame: engine.currentFrame + frameDelta)
                    }
                )
            }
            .padding(.horizontal, 12)
        }
        .padding(.vertical, 8)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

struct TransportBar: View {
    let currentFrame: Int64
    let totalFrames: Int64
    let sampleRate: Double

    var body: some View {
        HStack {
            Text(TimeFormatter.format(Double(currentFrame) / sampleRate))
                .monospacedDigit()
                .font(.caption)

            GeometryReader { geometry in
                let progress = totalFrames > 0
                    ? CGFloat(Double(currentFrame) / Double(totalFrames))
                    : 0

                ZStack(alignment: .leading) {
                    Rectangle()
                        .fill(Color.secondary.opacity(0.2))
                        .frame(height: 4)
                        .cornerRadius(2)

                    Rectangle()
                        .fill(Color.accentColor)
                        .frame(width: geometry.size.width * progress, height: 4)
                        .cornerRadius(2)
                }
            }
            .frame(height: 4)

            Text(TimeFormatter.format(Double(totalFrames) / sampleRate))
                .monospacedDigit()
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12)
    }
}

struct PlayPauseButton: View {
    let isPlaying: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                .font(.title2)
                .frame(width: 36, height: 36)
        }
        .buttonStyle(.plain)
        .keyboardShortcut(.space, modifiers: [])
    }
}

struct StopButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "stop.fill")
                .font(.title3)
                .frame(width: 28, height: 28)
        }
        .buttonStyle(.plain)
    }
}

struct SpeedControl: View {
    let speed: Float
    let onChange: (Float) -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "tortoise")
                .font(.caption)
                .foregroundStyle(.secondary)

            Slider(
                value: Binding(
                    get: { speed },
                    set: { onChange($0) }
                ),
                in: 0.25...1.0,
                step: 0.05
            )
            .frame(width: 120)

            Text("\(Int(speed * 100))%")
                .monospacedDigit()
                .font(.caption)
                .frame(width: 40, alignment: .trailing)
        }
    }
}

struct NudgeControls: View {
    let sampleRate: Double
    let onNudge: (Int64) -> Void

    var body: some View {
        HStack(spacing: 4) {
            Button {
                onNudge(-Int64(sampleRate * 5))
            } label: {
                Image(systemName: "gobackward.5")
            }
            .buttonStyle(.plain)

            Button {
                onNudge(-Int64(sampleRate))
            } label: {
                Image(systemName: "gobackward")
            }
            .buttonStyle(.plain)

            Button {
                onNudge(Int64(sampleRate))
            } label: {
                Image(systemName: "goforward")
            }
            .buttonStyle(.plain)

            Button {
                onNudge(Int64(sampleRate * 5))
            } label: {
                Image(systemName: "goforward.5")
            }
            .buttonStyle(.plain)
        }
    }
}
