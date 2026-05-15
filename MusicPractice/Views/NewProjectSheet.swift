import SwiftUI
import UniformTypeIdentifiers

struct NewProjectSheet: View {
    @EnvironmentObject var store: ProjectStore
    @Environment(\.dismiss) var dismiss

    @State private var projectName = ""
    @State private var selectedFileURL: URL?
    @State private var errorMessage: String?

    let onCreated: (Project) -> Void

    var body: some View {
        VStack(spacing: 20) {
            Text("New Project")
                .font(.title2)
                .fontWeight(.semibold)

            Form {
                TextField("Project Name", text: $projectName)
                    .textFieldStyle(.roundedBorder)

                HStack {
                    if let url = selectedFileURL {
                        Label(url.lastPathComponent, systemImage: "music.note")
                            .lineLimit(1)
                            .truncationMode(.middle)
                    } else {
                        Text("No file selected")
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Button("Choose MP3…") {
                        chooseFile()
                    }
                }

                if let error = errorMessage {
                    Text(error)
                        .foregroundStyle(.red)
                        .font(.caption)
                }
            }
            .formStyle(.grouped)

            HStack {
                Button("Cancel") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Spacer()

                Button("Create") {
                    createProject()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(projectName.isEmpty || selectedFileURL == nil)
                .buttonStyle(.borderedProminent)
            }
            .padding(.horizontal)
        }
        .padding()
        .frame(width: 450, height: 280)
    }

    private func chooseFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType.mp3, UTType.audio]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false

        if panel.runModal() == .OK {
            selectedFileURL = panel.url
            if projectName.isEmpty, let url = panel.url {
                projectName = url.deletingPathExtension().lastPathComponent
            }
        }
    }

    private func createProject() {
        guard let url = selectedFileURL else { return }

        do {
            let project = try store.createProject(name: projectName, mp3URL: url)
            onCreated(project)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
