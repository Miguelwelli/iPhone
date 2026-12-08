import SwiftUI

struct VRViewerView: View {
    @ObservedObject var settings: LensSettings
    @Environment(\.dismiss) private var dismiss
    @State private var showLensControls = false
    @State private var showInfo = false
    @State private var hudVisible = true

    var body: some View {
        ZStack {
            SBSRendererView(settings: settings).ignoresSafeArea()
            if hudVisible {
                VStack {
                    HStack {
                        Button { dismiss() } label: { Image(systemName: "chevron.left").font(.headline).padding(12).background(.black.opacity(0.55), in: Circle()) }
                        Spacer()
                        Label("MODO CLONE · DEMO", systemImage: "viewfinder").font(.caption.bold()).tracking(0.8).padding(.horizontal, 13).padding(.vertical, 10).background(.black.opacity(0.58), in: Capsule())
                        Spacer()
                        Button { showInfo = true } label: { Image(systemName: "info.circle").font(.headline).padding(12).background(.black.opacity(0.55), in: Circle()) }
                    }.padding(.horizontal, 18).padding(.top, 12)
                    Spacer()
                    HStack(spacing: 10) {
                        Image(systemName: "iphone.gen3.radiowaves.left.and.right")
                        Text("Gire o iPhone para a horizontal e coloque-o no VR Box")
                            .font(.caption).lineLimit(2)
                        Spacer(minLength: 0)
                        Button { showLensControls = true } label: { Label("Lentes", systemImage: "slider.horizontal.3").font(.caption.bold()).padding(.horizontal, 13).padding(.vertical, 11).background(NexusTheme.red, in: Capsule()) }
                    }.padding(13).background(.black.opacity(0.72), in: RoundedRectangle(cornerRadius: 18)).padding(.horizontal, 18).padding(.bottom, 12)
                }.foregroundStyle(.white).transition(.opacity)
            }
        }
        .background(.black)
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .contentShape(Rectangle())
        .onTapGesture { withAnimation(.easeInOut(duration: 0.2)) { hudVisible.toggle() } }
        .sheet(isPresented: $showLensControls) { LensControlsView(settings: settings).presentationDetents([.medium, .large]).presentationDragIndicator(.visible) }
        .alert("Modo de demonstração", isPresented: $showInfo) {
            Button("Entendi", role: .cancel) { }
        } message: {
            Text("O visor renderiza uma cena sintética duplicada para demonstrar SBS e os ajustes ópticos. Não recebe a imagem de outro app nem cria profundidade estereoscópica real.")
        }
        .toolbar(.hidden, for: .navigationBar)
    }
}

struct LensControlsView: View {
    @ObservedObject var settings: LensSettings
    var body: some View {
        NavigationStack {
            Form {
                Section("Geometria SBS") {
                    slider("Escala da imagem", value: $settings.scale, range: 0.55...1.15, display: "%.2f")
                    slider("Separação dos olhos", value: $settings.separation, range: 0...0.22, display: "%.2f")
                    slider("Alinhamento vertical", value: $settings.verticalAlignment, range: -0.18...0.18, display: "%.2f")
                }
                Section("Óptica") {
                    slider("Distorção de lente", value: $settings.distortion, range: 0...0.45, display: "%.2f")
                    Text("A correção é aproximada e serve como ajuste visual para VR Box; não substitui calibração óptica do headset.").font(.caption).foregroundStyle(NexusTheme.muted)
                }
                Section("Perspectiva") {
                    Label("Clone SBS", systemImage: "square.split.2x1.fill")
                    Text("A mesma fonte é duplicada para os dois olhos. Estéreo verdadeiro exigiria duas perspectivas capturadas pela fonte; um jogo mobile comum não fornece esse par ao app.").font(.caption).foregroundStyle(NexusTheme.muted)
                }
            }
            .scrollContentBackground(.hidden).background(NexusTheme.background)
            .navigationTitle("Ajustes de lentes").navigationBarTitleDisplayMode(.inline)
        }
    }
    private func slider(_ title: String, value: Binding<Float>, range: ClosedRange<Float>, display: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack { Text(title); Spacer(); Text(String(format: display, value.wrappedValue)).monospacedDigit().foregroundStyle(NexusTheme.muted) }
            Slider(value: value, in: range)
        }
    }
}

struct AboutView: View {
    @EnvironmentObject private var devices: DeviceCapabilities
    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 7) {
                        Text("NEXUS VR SCREEN").font(.title2.bold())
                        Text("Base iOS nativa para demonstração SBS, captura consentida via ReplayKit e telemetria de extensão.").font(.subheadline).foregroundStyle(NexusTheme.muted)
                    }.padding(.vertical, 6)
                }
                Section("Limites técnicos") {
                    Label("O ReplayKit não injeta frames de volta no jogo nem cria uma janela sobre outros apps.", systemImage: "hand.raised")
                    Label("Apps em segundo plano são suspensos; extensão e app não podem renderizar como um único processo.", systemImage: "rectangle.on.rectangle.slash")
                    Label("DRM, apps e políticas do sistema podem ocultar/bloquear conteúdo capturado.", systemImage: "lock.shield")
                    Label("O estéreo real depende de duas perspectivas de origem; não é sintetizado.", systemImage: "view.3d")
                }
                Section("Sensores e controle") {
                    LabeledContent("Controle GameController", value: devices.controllerName ?? "Não conectado")
                    LabeledContent("Pitch", value: String(format: "%.1f°", devices.pitch * 180 / .pi))
                    LabeledContent("Roll", value: String(format: "%.1f°", devices.roll * 180 / .pi))
                    Button("Calibrar orientação atual") { devices.calibrate() }
                    VStack(alignment: .leading) { Text("Sensibilidade do giroscópio"); Slider(value: Binding(get: { devices.sensitivity }, set: { devices.setSensitivity($0) }), in: 0.2...3.0) }
                    Text("A leitura e a calibração são locais. Não enviam comandos ao Blood Strike; o jogo precisa implementar suporte próprio ao controle.").font(.caption).foregroundStyle(NexusTheme.muted)
                }
                Section("Relato de validação") {
                    Text("A validação de compilação, captura em dispositivo e medição ponta a ponta requer macOS com Xcode, perfil de assinatura e iPhone físico. Este ambiente de desenvolvimento não inclui o toolchain Apple. O visualizador e os valores de captura não devem ser considerados testados em hardware.").font(.footnote).foregroundStyle(NexusTheme.muted)
                }
            }
            .scrollContentBackground(.hidden).background(NexusTheme.background)
            .navigationTitle("Sobre").navigationBarTitleDisplayMode(.inline)
        }
    }
}
