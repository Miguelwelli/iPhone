import SceneKit
import SpriteKit
import UIKit

/// Builds transient rendering scenes. Neither physics engine writes back to Project.
enum SceneFactory {
    static func make3D(_ project: Project, topDown: Bool, playing: Bool = false, store: ProjectStore? = nil) -> SCNScene {
        let scene = SCNScene()
        scene.background.contents = UIColor(red: 0.10, green: 0.14, blue: 0.19, alpha: 1)
        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.position = topDown ? SCNVector3(0, 10, 0.01) : SCNVector3(6, 6, 10)
        camera.look(at: SCNVector3Zero)
        if topDown { camera.camera?.usesOrthographicProjection = true; camera.camera?.orthographicScale = 8 }
        scene.rootNode.addChildNode(camera)
        let floor = SCNFloor()
        floor.firstMaterial?.diffuse.contents = UIColor(white: 0.22, alpha: 1)
        floor.reflectivity = 0
        let floorNode = SCNNode(geometry: floor)
        floorNode.position.y = -0.51
        floorNode.physicsBody = SCNPhysicsBody.static()
        scene.rootNode.addChildNode(floorNode)
        for object in project.objects {
            let node = SCNNode()
            switch object.kind {
            case .cube: node.geometry = SCNBox(width: 1, height: 1, length: 1, chamferRadius: 0)
            case .sphere: node.geometry = SCNSphere(radius: 0.5)
            case .plane: node.geometry = SCNPlane(width: 2, height: 2)
            case .cylinder: node.geometry = SCNCylinder(radius: 0.5, height: 1)
            case .light:
                node.light = SCNLight(); node.light?.type = .omni
                node.geometry = SCNSphere(radius: 0.12)
            case .camera:
                node.camera = SCNCamera()
                node.geometry = SCNPyramid(width: 0.4, height: 0.4, length: 0.4)
            case .sprite: continue
            case .model:
                if let filename = object.modelFile,
                   let url = store?.assetURL(projectID: project.id, filename: filename),
                   let imported = try? SCNScene(url: url, options: nil) {
                    for child in imported.rootNode.childNodes { node.addChildNode(child.clone()) }
                } else {
                    node.geometry = SCNBox(width: 1, height: 1, length: 1, chamferRadius: 0)
                    node.geometry?.firstMaterial?.diffuse.contents = UIColor.systemPink
                }
            }
            node.name = object.id.uuidString
            if object.kind != .model { node.geometry?.firstMaterial?.diffuse.contents = UIColor.systemBlue }
            node.position = SCNVector3(Float(object.position.x), Float(object.position.y), Float(object.position.z))
            node.eulerAngles = SCNVector3(Float(object.rotation.x), Float(object.rotation.y), Float(object.rotation.z))
            node.scale = SCNVector3(Float(object.scale.x), Float(object.scale.y), Float(object.scale.z))
            if object.physics != .none, object.kind != .light, object.kind != .camera, object.kind != .model {
                node.physicsBody = SCNPhysicsBody(type: object.physics == .dynamic ? .dynamic : .static, shape: nil)
            }
            scene.rootNode.addChildNode(node)
            if playing, object.animation.enabled, object.animation.isValid, object.physics == .none {
                let end = object.animation.destination
                let move = SCNAction.move(to: SCNVector3(Float(end.x), Float(end.y), Float(end.z)), duration: object.animation.duration)
                let action: SCNAction
                if object.animation.repeats {
                    let start = object.position
                    let back = SCNAction.move(to: SCNVector3(Float(start.x), Float(start.y), Float(start.z)), duration: object.animation.duration)
                    action = .repeatForever(.sequence([move, back]))
                } else { action = move }
                node.runAction(action, forKey: "motion")
            }
        }
        return scene
    }

    static func make2D(_ project: Project, store: ProjectStore? = nil, playing: Bool = false) -> SKScene {
        let scene = SKScene(size: CGSize(width: 600, height: 400))
        scene.scaleMode = .aspectFit
        scene.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        scene.backgroundColor = UIColor(red: 0.10, green: 0.14, blue: 0.19, alpha: 1)
        // The viewport boundary is a static collider, not part of the saved project.
        scene.physicsBody = SKPhysicsBody(edgeLoopFrom: CGRect(x: -300, y: -200, width: 600, height: 400))
        for object in project.objects where object.kind == .sprite {
            let node = SKSpriteNode(color: .systemBlue, size: CGSize(width: 50, height: 50))
            if let filename = object.textureFile,
               let url = store?.assetURL(projectID: project.id, filename: filename),
               let image = UIImage(contentsOfFile: url.path) {
                node.texture = SKTexture(image: image)
                node.colorBlendFactor = 0
            }
            node.name = object.id.uuidString
            node.position = CGPoint(x: object.position.x * 50, y: object.position.y * 50)
            node.zRotation = CGFloat(object.rotation.z)
            node.xScale = CGFloat(object.scale.x)
            node.yScale = CGFloat(object.scale.y)
            if object.physics != .none {
                node.physicsBody = SKPhysicsBody(rectangleOf: node.size)
                node.physicsBody?.isDynamic = object.physics == .dynamic
            }
            scene.addChild(node)
            if playing, object.animation.enabled, object.animation.isValid, object.physics == .none {
                let end = object.animation.destination
                let move = SKAction.move(to: CGPoint(x: end.x * 50, y: end.y * 50), duration: object.animation.duration)
                let action: SKAction
                if object.animation.repeats {
                    let back = SKAction.move(to: CGPoint(x: object.position.x * 50, y: object.position.y * 50), duration: object.animation.duration)
                    action = .repeatForever(.sequence([move, back]))
                } else { action = move }
                node.run(action, withKey: "motion")
            }
        }
        return scene
    }
}
