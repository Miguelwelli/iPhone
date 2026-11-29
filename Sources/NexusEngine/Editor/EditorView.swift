import SwiftUI
import SceneKit
import SpriteKit
import UniformTypeIdentifiers

struct EditorView: View {
    @State var project: Project
    let store: ProjectStore
    @State private var selectedID: UUID?
    @State private var topDown = false
    @State private var playing = false
    @State private var scene3D: SCNScene?
    @State private var scene2D: SKScene?
    @State private var error: String?
    @State private var importingImage = false
    @State private var importingModel = false
    @State private var exportingWeb = false
    @State private var webDocument: WebDocument?
    @State private var importTarget: UUID?

    var body: some View {
        editorContent
            .navigationTitle(project.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { editorToolbar }
            .onAppear(perform: rebuildScene)
            .onChange(of: topDown) { _, _ in rebuildScene() }
            .onChange(of: project) { _, _ in save(); rebuildScene() }
            .fileImporter(isPresented: $importingImage, allowedContentTypes: [.png, .jpeg]) { result in
                importImage(result)
            }
            .fileImporter(isPresented: $importingModel, allowedContentTypes: [UTType(filenameExtension: "usdz") ?? .data]) { result in
                importModel(result)
            }
            .fileExporter(isPresented: $exportingWeb, document: webDocument, contentType: .html, defaultFilename: "NexusGame") { result in
                if case .failure(let error) = result { self.error = error.localizedDescription }
            }
            .alert("Erro", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK") { error = nil }
            } message: { Text(error ?? "") }
    }

    private var editorContent: some View {
        VStack(spacing: 0) {
            viewport.frame(minHeight: 230, maxHeight: .infinity)
            playbackControls
            List {
                hierarchy
                if let index = project.objects.firstIndex(where: { $0.id == selectedID }) {
                    inspector(index: index)
                }
            }
            .disabled(playing)
            .frame(minHeight: 220, idealHeight: 300, maxHeight: 400)
        }
    }

    @ViewBuilder private var viewport: some View {
        if project.mode == .threeD {
            NativeSceneView(scene: scene3D, playing: playing)
        } else if let scene2D {
            SpriteView(scene: scene2D)
        } else {
            Color.black
        }
    }

    private var playbackControls: some View {
        HStack {
            Button { playing.toggle(); rebuildScene() } label: {
                Label(playing ? "Parar" : "Testar", systemImage: playing ? "stop.fill" : "play.fill")
            }.buttonStyle(.borderedProminent)
            if project.mode == .threeD {
                Picker("Visualização", selection: $topDown) {
                    Text("Perspectiva").tag(false)
                    Text("Superior").tag(true)
                }.pickerStyle(.segmented).disabled(playing)
            } else {
                Text(playing ? "Simulação temporária" : "1 unidade = 50 pontos").font(.caption).foregroundStyle(.secondary)
            }
        }.padding(8)
    }

    private var hierarchy: some View {
        Section("Hierarquia") {
            if project.objects.isEmpty { Text("Adicione um objeto pelo botão +.").foregroundStyle(.secondary) }
            ForEach(project.objects) { object in
                Button { selectedID = object.id } label: {
                    HStack {
                        Image(systemName: selectedID == object.id ? "checkmark.circle.fill" : "cube")
                        Text(object.name)
                        Spacer()
                        Text(object.kind.title).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .onDelete { offsets in
                let ids = offsets.map { project.objects[$0].id }
                project.objects.remove(atOffsets: offsets)
                if let selectedID, ids.contains(selectedID) { self.selectedID = nil }
            }
        }
    }

    private func inspector(index: Int) -> some View {
        Section("Inspetor") {
            TextField("Nome", text: $project.objects[index].name)
            vectorFields("Posição", value: $project.objects[index].position)
            vectorFields("Rotação (radianos)", value: $project.objects[index].rotation)
            vectorFields("Escala", value: $project.objects[index].scale)
            physicsControls(index: index)
            assetControls(index: index)
            animationControls(index: index)
            Button("Duplicar objeto") {
                var copy = project.objects[index]
                copy.id = UUID()
                copy.name += " cópia"
                project.objects.append(copy)
                selectedID = copy.id
            }
        }
    }

    @ViewBuilder private func physicsControls(index: Int) -> some View {
        let kind = project.objects[index].kind
        if kind != .light && kind != .camera && kind != .model {
            Picker("Física", selection: $project.objects[index].physics) {
                ForEach(PhysicsBody.allCases) { body in Text(body.title).tag(body) }
            }
        }
    }

    @ViewBuilder private func assetControls(index: Int) -> some View {
        if project.objects[index].kind == .model, let filename = project.objects[index].modelFile {
            assetStatus(filename: filename, present: "Modelo vinculado", missing: "Modelo não encontrado")
        }
        if project.objects[index].kind == .sprite {
            Button("Importar imagem para sprite") {
                importTarget = project.objects[index].id
                importingImage = true
            }
            if let filename = project.objects[index].textureFile {
                assetStatus(filename: filename, present: "Imagem vinculada", missing: "Imagem não encontrada")
                Button("Remover imagem do sprite") { project.objects[index].textureFile = nil }
            }
        }
    }

    private func assetStatus(filename: String, present: String, missing: String) -> some View {
        let exists = store.assetURL(projectID: project.id, filename: filename)
            .map { FileManager.default.fileExists(atPath: $0.path) } ?? false
        return Text(exists ? present : missing).font(.caption).foregroundStyle(.secondary)
    }

    @ViewBuilder private func animationControls(index: Int) -> some View {
        let animation = Binding<MotionAnimation>(
            get: { project.objects[index].animation },
            set: { project.objects[index].animation = $0 }
        )
        Toggle("Animar posição no teste", isOn: animation.enabled)
        if project.objects[index].animation.enabled {
            vectorFields("Destino", value: animation.destination)
            HStack {
                Text("Duração (s)")
                TextField("Duração", value: animation.duration, format: .number)
                    .keyboardType(.decimalPad)
            }
            Toggle("Repetir ida e volta", isOn: animation.repeats)
            if !project.objects[index].animation.isValid {
                Text("Duração permitida: 0,05 a 3600 segundos.").font(.caption).foregroundStyle(.orange)
            }
            if project.objects[index].physics != .none {
                Text("Desative a física para executar esta animação.").font(.caption).foregroundStyle(.orange)
            }
        }
    }

    @ToolbarContentBuilder private var editorToolbar: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Menu {
                ForEach(project.mode.availableObjects) { kind in
                    Button(kind.title) {
                        let object = SceneObject(kind: kind)
                        project.objects.append(object)
                        selectedID = object.id
                    }
                }
                if project.mode == .threeD {
                    Button("Importar modelo USDZ") { importingModel = true }
                }
            } label: { Label("Adicionar objeto", systemImage: "plus") }.disabled(playing)
        }
        ToolbarItem(placement: .secondaryAction) { Button("Salvar", action: save).disabled(playing) }
        if project.mode == .twoD {
            ToolbarItem(placement: .secondaryAction) {
                Button("Exportar cena 2D para web") { exportWeb() }.disabled(playing)
            }
        }
    }
    private func rebuildScene() {
        if project.mode == .threeD {
            scene3D = SceneFactory.make3D(project, topDown: topDown, playing: playing, store: store)
        } else {
            let scene = SceneFactory.make2D(project, store: store, playing: playing)
            scene.isPaused = !playing
            scene2D = scene
        }
    }
    private func importImage(_ result: Result<URL, Error>) {
        guard let target = importTarget else { return }
        importTarget = nil
        do {
            let url = try result.get()
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            guard let index = project.objects.firstIndex(where: { $0.id == target && $0.kind == .sprite }) else { return }
            let filename = try store.importImage(from: url, projectID: project.id)
            project.objects[index].textureFile = filename
        } catch { self.error = error.localizedDescription }
    }
    private func importModel(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            let filename = try store.importModel(from: url, projectID: project.id)
            var object = SceneObject(kind: .model)
            object.modelFile = filename
            project.objects.append(object)
            selectedID = object.id
        } catch { self.error = error.localizedDescription }
    }
    private func exportWeb() {
        do {
            webDocument = WebDocument(data: try WebExporter.export(project, store: store))
            exportingWeb = true
        } catch { self.error = error.localizedDescription }
    }
    private func save() {
        var snapshot = project
        snapshot.modifiedAt = Date()
        do { try store.save(snapshot) } catch { self.error = error.localizedDescription }
    }
    private func vectorFields(_ title: String, value: Binding<Vector3>) -> some View {
        VStack(alignment: .leading) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            HStack {
                numberField("X", value: value.x)
                numberField("Y", value: value.y)
                if project.mode == .threeD || title.hasPrefix("Rotação") { numberField("Z", value: value.z) }
            }
        }
    }
    private func numberField(_ axis: String, value: Binding<Double>) -> some View {
        HStack {
            Text(axis).font(.caption).foregroundStyle(.secondary)
            TextField(axis, value: value, format: .number).keyboardType(.numbersAndPunctuation)
        }
    }
}
