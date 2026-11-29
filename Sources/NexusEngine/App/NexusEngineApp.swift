import SwiftUI

@main
struct NexusEngineApp: App {
    var body: some Scene {
        WindowGroup { ProjectsView().preferredColorScheme(.dark) }
    }
}

struct ProjectsView: View {
    private let store = ProjectStore(root: FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("NexusProjects", isDirectory: true))
    @State private var projects: [Project] = []
    @State private var name = ""
    @State private var showingNew = false
    @State private var newMode: SceneMode = .threeD
    @State private var error: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if projects.isEmpty {
                        Text("Nenhum projeto ainda. Crie um para começar.").foregroundStyle(.secondary)
                    }
                    ForEach(projects) { project in
                        NavigationLink {
                            EditorView(project: project, store: store)
                        } label: {
                            HStack(spacing: 14) {
                                Image(systemName: "cube.transparent.fill").font(.title2).foregroundStyle(.blue)
                                VStack(alignment: .leading) {
                                    Text(project.name).font(.headline)
                                    Text("\(project.mode.title) · \(project.objects.count) objetos · \(project.modifiedAt.formatted(date: .abbreviated, time: .omitted))").font(.caption).foregroundStyle(.secondary)
                                }
                            }.padding(.vertical, 5)
                        }
                    }
                } header: { Text("Projetos locais") }
            }
            .navigationTitle("Nexus Engine")
            .toolbar {
                Menu {
                    ForEach(SceneMode.allCases) { mode in
                        Button("Projeto \(mode.title)") { newMode = mode; showingNew = true }
                    }
                } label: { Label("Novo projeto", systemImage: "plus") }
            }
            .onAppear(perform: reload)
            .alert("Novo projeto", isPresented: $showingNew) {
                TextField("Nome", text: $name)
                Button("Cancelar", role: .cancel) { name = "" }
                Button("Criar") { create() }
            } message: { Text("O projeto será salvo neste dispositivo.") }
            .alert("Aviso", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK") { error = nil }
            } message: { Text(error ?? "") }
        }
    }
    private func reload() {
        do {
            let result = try store.list()
            projects = result.projects
            if result.failures > 0 { error = "\(result.failures) projeto(s) não puderam ser abertos. Os demais continuam disponíveis." }
        } catch { self.error = error.localizedDescription }
    }
    private func create() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { error = "Informe um nome para o projeto."; return }
        do { try store.save(Project(name: trimmed, mode: newMode)); name = ""; reload() }
        catch { self.error = error.localizedDescription }
    }
}
