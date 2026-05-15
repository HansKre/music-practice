import SwiftUI

struct ProjectListView: View {
    @EnvironmentObject var store: ProjectStore
    @Binding var selectedProject: Project?
    @Binding var showingNewProject: Bool

    var body: some View {
        List(selection: Binding(
            get: { selectedProject?.id },
            set: { id in selectedProject = store.projects.first { $0.id == id } }
        )) {
            ForEach(store.projects) { project in
                ProjectRow(project: project)
                    .tag(project.id)
                    .contextMenu {
                        Button("Delete", role: .destructive) {
                            deleteProject(project)
                        }
                    }
            }
        }
        .navigationTitle("Projects")
        .toolbar {
            ToolbarItem {
                Button {
                    showingNewProject = true
                } label: {
                    Label("New Project", systemImage: "plus")
                }
            }
        }
        .overlay {
            if store.projects.isEmpty {
                EmptyProjectsPlaceholder {
                    showingNewProject = true
                }
            }
        }
    }

    private func deleteProject(_ project: Project) {
        try? store.deleteProject(project)
        if selectedProject?.id == project.id {
            selectedProject = nil
        }
    }
}

struct EmptyProjectsPlaceholder: View {
    let onCreate: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "music.note.list")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text("No Projects")
                .font(.title2)
                .foregroundStyle(.secondary)
            Button("Create Project", action: onCreate)
                .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
