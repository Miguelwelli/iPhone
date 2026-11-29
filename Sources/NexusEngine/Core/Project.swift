import Foundation

struct Vector3: Codable, Equatable {
    var x: Double = 0
    var y: Double = 0
    var z: Double = 0
}

enum ObjectKind: String, Codable, CaseIterable, Identifiable {
    case cube, sphere, plane, cylinder, light, camera, sprite, model
    var id: String { rawValue }
    var title: String {
        switch self {
        case .cube: return "Cubo"
        case .sphere: return "Esfera"
        case .plane: return "Plano"
        case .cylinder: return "Cilindro"
        case .light: return "Luz"
        case .camera: return "Câmera"
        case .sprite: return "Sprite"
        case .model: return "Modelo USDZ"
        }
    }
}

enum SceneMode: String, Codable, CaseIterable, Identifiable {
    case threeD, twoD
    var id: String { rawValue }
    var title: String { self == .threeD ? "3D" : "2D" }
    var availableObjects: [ObjectKind] {
        self == .threeD ? [.cube, .sphere, .plane, .cylinder, .light, .camera] : [.sprite]
    }
}

enum PhysicsBody: String, Codable, CaseIterable, Identifiable {
    case none, staticBody, dynamic
    var id: String { rawValue }
    var title: String {
        switch self {
        case .none: return "Nenhuma"
        case .staticBody: return "Estática"
        case .dynamic: return "Dinâmica"
        }
    }
}

/// A single position segment, optionally returning to its starting position.
struct MotionAnimation: Codable, Equatable {
    var enabled = false
    var destination = Vector3(x: 2, y: 0, z: 0)
    var duration: Double = 1
    var repeats = false

    var isValid: Bool {
        duration.isFinite && duration >= 0.05 && duration <= 3600 &&
        destination.x.isFinite && destination.y.isFinite && destination.z.isFinite
    }
}

struct SceneObject: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var kind: ObjectKind
    var position = Vector3()
    var rotation = Vector3()
    var scale = Vector3(x: 1, y: 1, z: 1)
    var physics: PhysicsBody = .none
    var textureFile: String?
    var modelFile: String?
    var animation = MotionAnimation()

    init(kind: ObjectKind) {
        self.kind = kind
        self.name = kind.title
    }

    private enum CodingKeys: String, CodingKey { case id, name, kind, position, rotation, scale, physics, textureFile, modelFile, animation }
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        kind = try values.decode(ObjectKind.self, forKey: .kind)
        position = try values.decode(Vector3.self, forKey: .position)
        rotation = try values.decode(Vector3.self, forKey: .rotation)
        scale = try values.decode(Vector3.self, forKey: .scale)
        physics = try values.decodeIfPresent(PhysicsBody.self, forKey: .physics) ?? .none
        textureFile = try values.decodeIfPresent(String.self, forKey: .textureFile)
        modelFile = try values.decodeIfPresent(String.self, forKey: .modelFile)
        animation = try values.decodeIfPresent(MotionAnimation.self, forKey: .animation) ?? MotionAnimation()
    }
}

struct Project: Codable, Identifiable, Equatable {
    static let currentVersion = 1
    var version = currentVersion
    var id = UUID()
    var name: String
    var mode: SceneMode = .threeD
    var objects: [SceneObject] = []
    var modifiedAt = Date()

    init(name: String, mode: SceneMode = .threeD) { self.name = name; self.mode = mode }

    private enum CodingKeys: String, CodingKey { case version, id, name, mode, objects, modifiedAt }
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        version = try values.decode(Int.self, forKey: .version)
        id = try values.decode(UUID.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        mode = try values.decodeIfPresent(SceneMode.self, forKey: .mode) ?? .threeD
        objects = try values.decode([SceneObject].self, forKey: .objects)
        modifiedAt = try values.decode(Date.self, forKey: .modifiedAt)
    }
}
