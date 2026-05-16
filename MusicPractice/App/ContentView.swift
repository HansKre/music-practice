import SwiftUI

struct ContentView: View {
    @EnvironmentObject var store: ProjectStore
    @State private var selectedProject: Project?
    @State private var showingNewProject = false

    var body: some View {
        NavigationSplitView {
            ProjectListView(
                selectedProject: $selectedProject,
                showingNewProject: $showingNewProject
            )
        } detail: {
            if let project = selectedProject {
                ProjectDetailView(project: project)
                    .id(project.id)
            } else {
                Text("Select or create a project")
                    .foregroundStyle(.secondary)
                    .font(.title2)
            }
        }
        .sheet(isPresented: $showingNewProject) {
            NewProjectSheet { project in
                selectedProject = project
            }
        }
        .onAppear {
            if let lastId = UserDefaults.standard.string(forKey: "lastProjectId"),
               let uuid = UUID(uuidString: lastId),
               let project = store.projects.first(where: { $0.id == uuid }) {
                selectedProject = project
            } else if let first = store.projects.first {
                selectedProject = first
            }
        }
        .onChange(of: selectedProject) { _, newProject in
            if let id = newProject?.id {
                UserDefaults.standard.set(id.uuidString, forKey: "lastProjectId")
            }
        }
    }
}
