import SwiftUI
import ARKit
import CoreMotion
import Network

@main
struct StormVRApp: App {
    var body: some Scene {
        WindowGroup {
            StormVRContentView()
                .preferredColorScheme(.dark)
        }
    }
}

@MainActor
final class StormVRTracker: NSObject, ObservableObject, ARSessionDelegate {
    @Published var pcIP: String = UserDefaults.standard.string(forKey: "stormvr_pc_ip") ?? "192.168.1.100" {
        didSet { UserDefaults.standard.set(pcIP, forKey: "stormvr_pc_ip") }
    }
    @Published var pcPort: String = UserDefaults.standard.string(forKey: "stormvr_pc_port") ?? "4242" {
        didSet { UserDefaults.standard.set(pcPort, forKey: "stormvr_pc_port") }
    }
    @Published var isStreaming: Bool = false
    @Published var statusText: String = "Desconectado"
    @Published var positionText: String = "0.00, 0.00, 0.00"
    @Published var packetsSent: Int = 0

    private let arSession = ARSession()
    private var connection: NWConnection?

    override init() {
        super.init()
        arSession.delegate = self
    }

    func toggleStreaming() {
        if isStreaming {
            stop()
        } else {
            start()
        }
    }

    func start() {
        guard let portNum = UInt16(pcPort), let port = NWEndpoint.Port(rawValue: portNum) else {
            statusText = "Porta inválida"
            return
        }
        let host = NWEndpoint.Host(pcIP.trimmingCharacters(in: .whitespacesAndNewlines))
        let conn = NWConnection(host: host, port: port, using: .udp)
        conn.stateUpdateHandler = { [weak self] state in
            Task { @MainActor in
                switch state {
                case .ready:
                    self?.statusText = "Transmitindo 6DoF via UDP"
                case .failed(let err):
                    self?.statusText = "Erro: \(err.localizedDescription)"
                default:
                    break
                }
            }
        }
        conn.start(queue: .global(qos: .userInteractive))
        connection = conn

        let config = ARWorldTrackingConfiguration()
        config.worldAlignment = .gravity
        arSession.run(config, options: [.resetTracking, .removeExistingAnchors])
        isStreaming = true
        packetsSent = 0
        statusText = "Iniciando ARKit 6DoF..."
    }

    func stop() {
        arSession.pause()
        connection?.cancel()
        connection = nil
        isStreaming = false
        statusText = "Desconectado"
    }

    nonisolated func session(_ session: ARSession, didUpdate frame: ARFrame) {
        let t = frame.camera.transform
        let pos = SIMD3<Float>(t.columns.3.x, t.columns.3.y, t.columns.3.z)
        let quat = simd_quatf(t)
        let payload = String(
            format: "{\"px\":%.4f,\"py\":%.4f,\"pz\":%.4f,\"qx\":%.4f,\"qy\":%.4f,\"qz\":%.4f,\"qw\":%.4f}\n",
            pos.x, pos.y, pos.z, quat.imag.x, quat.imag.y, quat.imag.z, quat.real
        )

        Task { @MainActor in
            self.positionText = String(format: "%.2f, %.2f, %.2f", pos.x, pos.y, pos.z)
            guard let conn = self.connection, let data = payload.data(using: .utf8) else { return }
            conn.send(content: data, completion: .contentProcessed { _ in })
            self.packetsSent += 1
        }
    }
}

struct StormVRContentView: View {
    @StateObject private var tracker = StormVRTracker()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    VStack(spacing: 6) {
                        Image(systemName: "visionpro")
                            .font(.system(size: 48))
                            .foregroundStyle(.cyan)
                        Text("StormVR iOS")
                            .font(.system(size: 26, weight: .bold, design: .rounded))
                        Text("Rastreamento 6DoF (ARKit) para PC SteamVR")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top, 12)

                    VStack(alignment: .leading, spacing: 12) {
                        Text("Conexão com o PC (StormVR Driver)")
                            .font(.headline)

                        TextField("IP do PC (ex: 192.168.1.100)", text: $tracker.pcIP)
                            .keyboardType(.numbersAndPunctuation)
                            .padding(12)
                            .background(Color.white.opacity(0.08))
                            .clipShape(RoundedRectangle(cornerRadius: 12))

                        TextField("Porta UDP (ex: 4242)", text: $tracker.pcPort)
                            .keyboardType(.numberPad)
                            .padding(12)
                            .background(Color.white.opacity(0.08))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .padding(16)
                    .background(Color.white.opacity(0.05))
                    .clipShape(RoundedRectangle(cornerRadius: 16))

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Circle()
                                .fill(tracker.isStreaming ? Color.green : Color.red)
                                .frame(width: 10, height: 10)
                            Text(tracker.statusText)
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                        }
                        Text("Posição 6DoF: \(tracker.positionText)")
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                        Text("Pacotes enviados: \(tracker.packetsSent)")
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                    }
                    .padding(16)
                    .background(Color.white.opacity(0.05))
                    .clipShape(RoundedRectangle(cornerRadius: 16))

                    Button {
                        tracker.toggleStreaming()
                    } label: {
                        Text(tracker.isStreaming ? "PARAR TRACKING 6DoF" : "INICIAR TRACKING 6DoF")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 18)
                            .background(tracker.isStreaming ? Color.red : Color.cyan)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                    }
                }
                .padding(18)
            }
            .background(Color.black.ignoresSafeArea())
        }
    }
}
