import AVFoundation
import Foundation

final class ProjectStore: ObservableObject {
    @Published var projects: [Project] = []

    private let fileManager = FileManager.default
    private var saveWorkItems: [UUID: DispatchWorkItem] = [:]

    var rootDirectory: URL {
        let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("MusicPractice", isDirectory: true)
        try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    init() {
        loadAllProjects()
    }

    // MARK: - Directory helpers

    func projectDirectory(for project: Project) -> URL {
        rootDirectory.appendingPathComponent(project.id.uuidString, isDirectory: true)
    }

    func projectJSONURL(for project: Project) -> URL {
        projectDirectory(for: project).appendingPathComponent("project.json")
    }

    func audioFileURL(for project: Project) -> URL {
        projectDirectory(for: project).appendingPathComponent(project.mp3FileName)
    }

    // MARK: - CRUD

    func createProject(name: String, mp3URL: URL) throws -> Project {
        let mp3FileName = mp3URL.lastPathComponent
        var project = Project(name: name, mp3FileName: mp3FileName)

        let dir = projectDirectory(for: project)
        try fileManager.createDirectory(at: dir, withIntermediateDirectories: true)

        let destURL = dir.appendingPathComponent(mp3FileName)
        try fileManager.copyItem(at: mp3URL, to: destURL)

        // Read audio metadata
        if let audioInfo = AudioMetadataReader.read(url: destURL) {
            project.sampleRate = audioInfo.sampleRate
            project.totalFrames = audioInfo.totalFrames
        }

        try saveProject(project)
        projects.append(project)
        return project
    }

    func saveProject(_ project: Project) throws {
        var updated = project
        updated.updatedAt = Date()
        let data = try JSONEncoder().encode(updated)
        let url = projectJSONURL(for: project)
        try data.write(to: url, options: .atomic)

        if let index = projects.firstIndex(where: { $0.id == project.id }) {
            projects[index] = updated
        }
    }

    func saveProjectDebounced(_ project: Project) {
        saveWorkItems[project.id]?.cancel()
        let item = DispatchWorkItem { [weak self] in
            self?.saveWorkItems.removeValue(forKey: project.id)
            try? self?.saveProject(project)
        }
        saveWorkItems[project.id] = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: item)
    }

    func deleteProject(_ project: Project) throws {
        let dir = projectDirectory(for: project)
        try fileManager.removeItem(at: dir)
        projects.removeAll { $0.id == project.id }
    }

    func loadAllProjects() {
        guard fileManager.fileExists(atPath: rootDirectory.path) else { return }
        guard let contents = try? fileManager.contentsOfDirectory(
            at: rootDirectory,
            includingPropertiesForKeys: [.isDirectoryKey]
        ) else { return }

        projects = contents.compactMap { dir in
            let jsonURL = dir.appendingPathComponent("project.json")
            guard let data = try? Data(contentsOf: jsonURL) else { return nil }
            return try? JSONDecoder().decode(Project.self, from: data)
        }.sorted { $0.updatedAt > $1.updatedAt }
    }
}

// MARK: - Audio metadata helper

enum AudioMetadataReader {
    struct Info {
        let sampleRate: Double
        let totalFrames: Int64
    }

    static func read(url: URL) -> Info? {
        guard let file = try? AVAudioFile(forReading: url) else { return nil }
        return Info(
            sampleRate: file.processingFormat.sampleRate,
            totalFrames: Int64(file.length)
        )
    }
}
