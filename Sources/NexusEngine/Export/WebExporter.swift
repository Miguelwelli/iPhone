import Foundation
import SwiftUI
import UniformTypeIdentifiers

/// An intentionally small, self-contained runtime for the supported 2D subset.
enum WebExporter {
    struct Sprite: Encodable {
        let position: Vector3
        let rotation: Vector3
        let scale: Vector3
        let animation: MotionAnimation
        let image: String?
    }
    enum ExportError: LocalizedError {
        case unsupported(String)
        var errorDescription: String? {
            switch self { case .unsupported(let message): return message }
        }
    }
    static func export(_ project: Project, store: ProjectStore) throws -> Data {
        guard project.mode == .twoD else { throw ExportError.unsupported("Exportação web disponível apenas para cenas 2D.") }
        var sprites: [Sprite] = []
        for object in project.objects {
            guard object.kind == .sprite else { throw ExportError.unsupported("A cena contém um objeto não suportado pela exportação web.") }
            guard object.physics == .none else { throw ExportError.unsupported("A exportação web ainda não suporta física. Desative-a antes de exportar.") }
            guard !object.animation.enabled || object.animation.isValid else { throw ExportError.unsupported("Uma animação possui duração ou destino inválido.") }
            var image: String?
            if let filename = object.textureFile {
                guard let url = store.assetURL(projectID: project.id, filename: filename),
                      ["png", "jpg"].contains(url.pathExtension),
                      let data = try? Data(contentsOf: url), !data.isEmpty, data.count <= 10 * 1024 * 1024 else {
                    throw ExportError.unsupported("Uma imagem do projeto está ausente ou é inválida.")
                }
                let type = url.pathExtension == "png" ? "image/png" : "image/jpeg"
                image = "data:\(type);base64,\(data.base64EncodedString())"
            }
            sprites.append(Sprite(position: object.position, rotation: object.rotation, scale: object.scale, animation: object.animation, image: image))
        }
        // Base64 prevents project data from terminating the script element.
        let payload = try JSONEncoder().encode(sprites).base64EncodedString()
        let html = """
        <!doctype html><html lang="pt-BR"><head><meta charset="utf-8">
        <meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
        <title>Nexus Engine - cena 2D</title><style>
        html,body{margin:0;width:100%;height:100%;background:#192430;display:grid;place-items:center}
        canvas{width:min(100vw,150vh);height:auto;max-height:100vh;object-fit:contain}
        </style></head><body><canvas id="scene" width="600" height="400"></canvas><script>
        const bytes=Uint8Array.from(atob("\(payload)"),c=>c.charCodeAt(0));
        const sprites=JSON.parse(new TextDecoder().decode(bytes));
        const canvas=document.getElementById('scene'),ctx=canvas.getContext('2d');
        for(const s of sprites){ if(s.image){s.img=new Image();s.img.src=s.image;} }
        const start=performance.now();
        function draw(now){
          ctx.fillStyle='#1a2430';ctx.fillRect(0,0,600,400);
          for(const s of sprites){
            let x=s.position.x,y=s.position.y;
            if(s.animation.enabled){
              let t=(now-start)/1000/s.animation.duration;
              if(s.animation.repeats){t=t%2; if(t>1)t=2-t;}else t=Math.min(1,t);
              x+=(s.animation.destination.x-x)*t;y+=(s.animation.destination.y-y)*t;
            }
            ctx.save();ctx.translate(300+x*50,200-y*50);ctx.rotate(-s.rotation.z);ctx.scale(s.scale.x,s.scale.y);
            if(s.img && s.img.complete && s.img.naturalWidth)ctx.drawImage(s.img,-25,-25,50,50);
            else {ctx.fillStyle='#007aff';ctx.fillRect(-25,-25,50,50);}ctx.restore();
          }
          requestAnimationFrame(draw);
        }
        requestAnimationFrame(draw);
        </script></body></html>
        """
        return Data(html.utf8)
    }
}

struct WebDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.html] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}
