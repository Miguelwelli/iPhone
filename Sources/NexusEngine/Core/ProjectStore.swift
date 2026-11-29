import Foundation
import ImageIO
import SceneKit
import UniformTypeIdentifiers

/// Each project has an independent directory and an atomically replaced manifest.
final class ProjectStore {
    let root: URL
    private let files: FileManager

    init(root: URL, files: FileManager = .default) {
        self.root = root
        self.files = files
    }

    private func directory(for id: UUID) -> URL {
        root.appendingPathComponent(id.uuidString, isDirectory: true)
    }

    func save(_ project: Project) throws {
        let directory = directory(for: project.id)
        try files.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(project)
        try data.write(to: directory.appendingPathComponent("project.json"), options: .atomic)
    }

    func load(id: UUID) throws -> Project {
        let data = try Data(contentsOf: directory(for: id).appendingPathComponent("project.json"))
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let project = try decoder.decode(Project.self, from: data)
        guard project.id == id, project.version == Project.currentVersion else {
            throw StoreError.invalidManifest
        }
        return project
    }

    /// A corrupt project must not hide the remaining projects.
    func list() throws -> (projects: [Project], failures: Int) {
        try files.createDirectory(at: root, withIntermediateDirectories: true)
        let entries = try files.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
        var projects: [Project] = []
        var failures = 0
        for entry in entries {
            guard let id = UUID(uuidString: entry.lastPathComponent) else { continue }
            do { projects.append(try load(id: id)) } catch { failures += 1 }
        }
        return (projects.sorted { $0.modifiedAt > $1.modifiedAt }, failures)
    }

    /// Imported assets are addressed by generated filenames, never user-supplied paths.
    func assetURL(projectID: UUID, filename: String) -> URL? {
        let parts = filename.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 2, UUID(uuidString: String(parts[0])) != nil,
              ["png", "jpg", "usdz"].contains(String(parts[1])) else { return nil }
        return directory(for: projectID).appendingPathComponent("Assets", isDirectory: true)
            .appendingPathComponent(filename, isDirectory: false)
    }

    /// The caller owns the security-scoped access while this method reads the file.
    func importImage(from source: URL, projectID: UUID) throws -> String {
        let limit = 10 * 1024 * 1024
        let handle = try FileHandle(forReadingFrom: source)
        defer { try? handle.close() }
        let data = try handle.read(upToCount: limit + 1) ?? Data()
        guard !data.isEmpty, data.count <= limit,
              let image = CGImageSourceCreateWithData(data as CFData, nil),
              let type = CGImageSourceGetType(image) as String?,
              let properties = CGImageSourceCopyPropertiesAtIndex(image, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0, width <= 4096, height <= 4096,
              CGImageSourceCreateImageAtIndex(image, 0, nil) != nil else { throw StoreError.invalidImage }
        let ext: String
        switch type {
        case UTType.png.identifier: ext = "png"
        case UTType.jpeg.identifier: ext = "jpg"
        default: throw StoreError.invalidImage
        }
        // Do not create a new project accidentally from an invalid project ID.
        _ = try load(id: projectID)
        let filename = "\(UUID().uuidString).\(ext)"
        guard let destination = assetURL(projectID: projectID, filename: filename) else { throw StoreError.invalidImage }
        try files.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: destination, options: .atomic)
        return filename
    }

    /// Import a self-contained USDZ after bounded reading and SceneKit parsing.
    func importModel(from source: URL, projectID: UUID) throws -> String {
        guard source.pathExtension.lowercased() == "usdz" else { throw StoreError.invalidModel }
        _ = try load(id: projectID)
        let handle = try FileHandle(forReadingFrom: source)
        defer { try? handle.close() }
        let limit = 25 * 1024 * 1024
        let data = try handle.read(upToCount: limit + 1) ?? Data()
        guard !data.isEmpty, data.count <= limit else { throw StoreError.invalidModel }
        let filename = "\(UUID().uuidString).usdz"
        guard let destination = assetURL(projectID: projectID, filename: filename) else { throw StoreError.invalidModel }
        try files.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: destination, options: .atomic)
        do {
            let scene = try SCNScene(url: destination, options: nil)
            guard !scene.rootNode.childNodes.isEmpty else { throw StoreError.invalidModel }
        } catch {
            try? files.removeItem(at: destination)
            throw StoreError.invalidModel
        }
        return filename
    }

    enum StoreError: LocalizedError {
        case invalidManifest, invalidImage, invalidModel
        var errorDescription: String? {
            switch self {
            case .invalidManifest: return "Projeto inválido ou versão não suportada."
            case .invalidModel: return "Use um modelo USDZ válido de até 25 MB compatível com SceneKit."
            case .invalidImage: return "Use uma imagem PNG ou JPEG válida, de até 10 MB e 4096 × 4096 pixels."
            }
        }
    }
}
