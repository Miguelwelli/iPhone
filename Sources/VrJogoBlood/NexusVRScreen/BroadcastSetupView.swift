import ReplayKit
import SwiftUI
import UIKit

struct BroadcastPicker: UIViewRepresentable {
    func makeUIView(context: Context) -> RPSystemBroadcastPickerView {
        let picker = RPSystemBroadcastPickerView(frame: CGRect(x: 0, y: 0, width: 64, height: 64))
        picker.preferredExtension = "com.nexusvrscreen.app.broadcast"
        picker.showsMicrophoneButton = false
        return picker
    }
    func updateUIView(_ uiView: RPSystemBroadcastPickerView, context: Context) {}
}

struct BroadcastSetupView: View {
    @State private var status = SharedBroadcastState.read()
    @State private var thumbnail: UIImage?
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    pageHeader("Transmissão", subtitle: "A captura é iniciada e controlada pelo iOS.")
                    HStack(spacing: 15) {
                        ZStack {
                            Circle().fill(status.isBroadcasting ? NexusTheme.red.opacity(0.14) : .white.opacity(0.06)).frame(width: 58, height: 58)
                            Image(systemName: status.isBroadcasting ? "dot.radiowaves.left.and.right" : "record.circle").font(.title2).foregroundStyle(status.isBroadcasting ? NexusTheme.red : NexusTheme.muted)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(status.isBroadcasting ? "Transmissão ativa" : "Aguardando transmissão").font(.headline)
                            Text(status.isBroadcasting ? "\(status.videoFrames) quadros recebidos" : "Nenhuma sessão reportada pela extensão").font(.caption).foregroundStyle(NexusTheme.muted)
                        }
                        Spacer()
                        BroadcastPicker().frame(width: 58, height: 58).accessibilityLabel("Abrir seletor de transmissão do iOS")
                    }.padding(15).background(NexusTheme.panel, in: RoundedRectangle(cornerRadius: 20))

                    if let thumbnail {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("QUADRO DE DIAGNÓSTICO · ATUALIZAÇÃO APROX. 2 S").font(.caption2.bold()).tracking(0.6).foregroundStyle(NexusTheme.muted)
                            Image(uiImage: thumbnail).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 14))
                        }
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        sectionTitle("MÉTRICAS DA EXTENSÃO", subtitle: "Amostras recebidas; não representam latência ponta a ponta.")
                        metric("Resolução", value: status.lastFrameWidth > 0 ? "\(status.lastFrameWidth) × \(status.lastFrameHeight)" : "—")
                        metric("Intervalo entre quadros", value: status.lastFrameIntervalMS > 0 ? String(format: "%.1f ms", status.lastFrameIntervalMS) : "—")
                        metric("Tempo local de processamento", value: status.lastProcessingMS > 0 ? String(format: "%.2f ms", status.lastProcessingMS) : "—")
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        Text("COMO TESTAR").font(.caption.bold()).tracking(1).foregroundStyle(NexusTheme.red)
                        instruction("1", "Abra o Controle Central e mantenha pressionado Gravação da Tela.")
                        instruction("2", "Escolha Nexus Broadcast e confirme Iniciar Transmissão.")
                        instruction("3", "Abra um app de teste. Ao voltar para o Nexus, confira somente as métricas e a miniatura.")
                    }.padding(15).background(NexusTheme.panel, in: RoundedRectangle(cornerRadius: 18))
                    Text("Limitação importante: o processo do app é suspenso quando outro app fica em primeiro plano. A extensão e o app são processos separados; esta build compartilha apenas estatísticas e um JPEG de baixa frequência, não vídeo em tempo real. Logo, ela não consegue exibir o jogo simultaneamente no mesmo iPhone.")
                        .font(.footnote).foregroundStyle(.white.opacity(0.72)).padding(14).background(NexusTheme.red.opacity(0.09), in: RoundedRectangle(cornerRadius: 14))
                }.padding(20)
            }.background(NexusTheme.background.ignoresSafeArea()).toolbar(.hidden, for: .navigationBar)
            .onReceive(timer) { _ in refresh() }
            .onAppear(perform: refresh)
        }
    }

    private func refresh() {
        status = SharedBroadcastState.read()
        guard let root = SharedBroadcastState.containerURL(), let data = try? Data(contentsOf: root.appendingPathComponent(SharedBroadcastState.thumbnailFile)), let image = UIImage(data: data) else { return }
        thumbnail = image
    }
    private func metric(_ name: String, value: String) -> some View {
        HStack { Text(name).foregroundStyle(NexusTheme.muted); Spacer(); Text(value).font(.system(.footnote, design: .monospaced).weight(.semibold)) }.font(.footnote).padding(.vertical, 4)
    }
    private func instruction(_ number: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) { Text(number).font(.caption.bold()).foregroundStyle(NexusTheme.red).frame(width: 20, height: 20).background(NexusTheme.red.opacity(0.14), in: Circle()); Text(text).font(.footnote).foregroundStyle(.white.opacity(0.78)) }
    }
}
