import SwiftUI

struct ProjectDetailView: View {
    @EnvironmentObject var store: ProjectStore
    @StateObject private var engine = AudioEngine()
    @StateObject private var waveformData = WaveformData()

    @State private var project: Project
    @State private var activeSelectionId: UUID?
    @State private var errorMessage: String?
    @State private var isRenamingSelection = false

    init(project: Project) {
        _project = State(initialValue: project)
    }

    var body: some View {
        VStack(spacing: 0) {
            if let error = errorMessage {
                ErrorBanner(message: error)
            }

            WaveformSection(
                waveformData: waveformData,
                engine: engine,
                selections: $project.selections,
                totalFrames: project.totalFrames,
                activeSelectionId: activeSelectionId,
                onCreateSelection: createSelection,
                onDeleteSelection: deleteSelection,
                onSeek: { engine.seek(toFrame: $0) }
            )

            Divider()

            PlaybackControls(
                engine: engine,
                sampleRate: project.sampleRate,
                totalFrames: project.totalFrames
            )

            Divider()

            SelectionListView(
                selections: $project.selections,
                activeSelectionId: $activeSelectionId,
                isRenaming: $isRenamingSelection,
                sampleRate: project.sampleRate,
                onActivate: activateSelection,
                onDelete: deleteSelection
            )
            .frame(minHeight: 150)
        }
        .navigationTitle(project.name)
        .onKeyPress("r") {
            guard !isRenamingSelection else { return .ignored }
            engine.restart()
            return .handled
        }
        .onAppear(perform: loadAudio)
        .onChange(of: project.selections) { _, newSelections in
            store.saveProjectDebounced(project)
            if let activeId = activeSelectionId,
               let sel = newSelections.first(where: { $0.id == activeId }) {
                engine.updateLoopBounds(startFrame: sel.startFrame, endFrame: sel.endFrame)
            }
        }
    }

    private func loadAudio() {
        let audioURL = store.audioFileURL(for: project)
        do {
            try engine.loadFile(url: audioURL)
            if let buffer = engine.pcmBuffer {
                waveformData.load(from: buffer)
            }
            // Update project metadata if needed
            if project.totalFrames == 0 {
                project.sampleRate = engine.sampleRate
                project.totalFrames = engine.totalFrames
                store.saveProjectDebounced(project)
            }
        } catch {
            errorMessage = "Failed to load audio: \(error.localizedDescription)"
        }
    }

    private func createSelection(startFrame: Int64, endFrame: Int64) {
        let count = project.selections.count + 1
        let selection = Selection(
            name: "Section \(count)",
            startFrame: startFrame,
            endFrame: endFrame
        )
        project.selections.append(selection)
        activeSelectionId = selection.id
    }

    private func activateSelection(_ selection: Selection?) {
        if let sel = selection {
            engine.setLoop(startFrame: sel.startFrame, endFrame: sel.endFrame)
        } else {
            engine.clearLoop()
        }
    }

    private func deleteSelection(_ selection: Selection) {
        project.selections.removeAll { $0.id == selection.id }
        if activeSelectionId == selection.id {
            activeSelectionId = nil
            engine.clearLoop()
        }
    }
}

struct WaveformSection: View {
    @ObservedObject var waveformData: WaveformData
    @ObservedObject var engine: AudioEngine
    @Binding var selections: [Selection]
    let totalFrames: Int64
    let activeSelectionId: UUID?
    let onCreateSelection: (Int64, Int64) -> Void
    let onDeleteSelection: (Selection) -> Void
    let onSeek: (Int64) -> Void

    var body: some View {
        Group {
            if waveformData.isLoading {
                ProgressView("Loading waveform…")
                    .frame(height: 224)
            } else if waveformData.bins.isEmpty {
                Text("No waveform data")
                    .foregroundStyle(.secondary)
                    .frame(height: 224)
            } else {
                WaveformView(
                    waveformData: waveformData,
                    totalFrames: totalFrames,
                    currentFrame: engine.currentFrame,
                    selections: $selections,
                    activeSelectionId: activeSelectionId,
                    onCreateSelection: onCreateSelection,
                    onDeleteSelection: onDeleteSelection,
                    onSeek: onSeek
                )
            }
        }
        .padding()
    }
}

struct ErrorBanner: View {
    let message: String

    var body: some View {
        HStack {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.yellow)
            Text(message)
                .font(.caption)
            Spacer()
        }
        .padding(8)
        .background(Color.red.opacity(0.1))
    }
}
