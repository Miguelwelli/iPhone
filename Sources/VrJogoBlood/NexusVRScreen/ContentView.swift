import SwiftUI

struct ContentView: View {
    @State private var selectedTab = 0
    @StateObject private var lens = LensSettings()

    var body: some View {
        TabView(selection: $selectedTab) {
            HomeView(lens: lens).tabItem { Label("Início", systemImage: "house.fill") }.tag(0)
            GameLibraryView().tabItem { Label("Biblioteca", systemImage: "square.grid.2x2.fill") }.tag(1)
            BroadcastSetupView().tabItem { Label("Transmissão", systemImage: "dot.radiowaves.left.and.right") }.tag(2)
            NavigationStack { VRViewerView(settings: lens) }.tabItem { Label("Visualizador", systemImage: "viewfinder") }.tag(3)
        }
        .background(NexusTheme.background)
        .toolbarBackground(NexusTheme.background, for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
    }
}

struct HomeView: View {
    @ObservedObject var lens: LensSettings
    @EnvironmentObject private var devices: DeviceCapabilities

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("NEXUS").font(.system(size: 13, weight: .bold, design: .rounded)).tracking(3).foregroundStyle(NexusTheme.red)
                            Text("VR SCREEN").font(.system(size: 30, weight: .black, design: .rounded)).tracking(1)
                            Text("Seu iPhone. Um novo ponto de vista.").font(.subheadline).foregroundStyle(NexusTheme.muted)
                        }
                        Spacer()
                        Image(systemName: "viewfinder.circle.fill").font(.system(size: 34)).foregroundStyle(NexusTheme.red)
                    }
                    demoCard
                    VStack(alignment: .leading, spacing: 12) {
                        sectionTitle("PRONTO PARA COMEÇAR", subtitle: "Uma experiência VR segura e independente do jogo")
                        NavigationLink { BroadcastSetupView() } label: {
                            ActionRow(icon: "dot.radiowaves.left.and.right", title: "Configurar transmissão", detail: "Capture com consentimento do iOS", accent: true)
                        }.buttonStyle(.plain)
                        NavigationLink { GameLibraryView() } label: {
                            ActionRow(icon: "square.grid.2x2", title: "Biblioteca de jogos", detail: "Atalhos e instruções de uso")
                        }.buttonStyle(.plain)
                    }
                    HStack(spacing: 12) {
                        StatusTile(title: "CONTROLE", value: devices.controllerName ?? "Não detectado", icon: "gamecontroller")
                        StatusTile(title: "MOVIMENTO", value: "\(Int(devices.pitch * 180 / .pi))° pitch", icon: "gyroscope")
                    }
                    NavigationLink { AboutView() } label: { Label("Sobre e limitações técnicas", systemImage: "info.circle").font(.footnote).foregroundStyle(NexusTheme.muted) }
                }
                .padding(20)
            }
            .background(NexusTheme.background.ignoresSafeArea())
            .navigationBarHidden(true)
        }
    }

    private var demoCard: some View {
        NavigationLink { VRViewerView(settings: lens) } label: {
            ZStack(alignment: .bottomLeading) {
                RoundedRectangle(cornerRadius: 22).fill(LinearGradient(colors: [NexusTheme.red.opacity(0.34), Color(red: 0.08, green: 0.09, blue: 0.15), .black], startPoint: .topLeading, endPoint: .bottomTrailing))
                Circle().fill(NexusTheme.red.opacity(0.34)).frame(width: 110).blur(radius: 40).offset(x: 190, y: -55)
                VStack(alignment: .leading, spacing: 10) {
                    Label("DEMO INTERATIVA", systemImage: "play.circle.fill").font(.caption.bold()).tracking(1).foregroundStyle(.white.opacity(0.85))
                    Text("Experimente o modo SBS").font(.title3.bold())
                    Text("Cena animada em tempo real · sem jogo ou transmissão").font(.caption).foregroundStyle(.white.opacity(0.68))
                    HStack { Text("ABRIR VISUALIZADOR").font(.caption2.bold()).tracking(1); Image(systemName: "arrow.up.right") }
                        .padding(.top, 4).foregroundStyle(NexusTheme.red)
                }.padding(20)
            }.frame(height: 190).clipShape(RoundedRectangle(cornerRadius: 22)).overlay(RoundedRectangle(cornerRadius: 22).stroke(.white.opacity(0.07)))
        }.buttonStyle(.plain)
    }
}

struct GameLibraryView: View {
    private let games = [("Blood Strike", "Jogo externo · não modificado", "target"), ("Outros jogos", "Use a transmissão de tela autorizada", "gamecontroller")]
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    pageHeader("Biblioteca", subtitle: "O Nexus não altera nem controla jogos de terceiros.")
                    ForEach(games, id: \.0) { game in
                        HStack(spacing: 14) {
                            RoundedRectangle(cornerRadius: 14).fill(NexusTheme.red.opacity(0.13)).frame(width: 54, height: 54).overlay(Image(systemName: game.2).foregroundStyle(NexusTheme.red).font(.title3))
                            VStack(alignment: .leading, spacing: 5) { Text(game.0).font(.headline); Text(game.1).font(.caption).foregroundStyle(NexusTheme.muted) }
                            Spacer(); Image(systemName: "info.circle").foregroundStyle(NexusTheme.muted)
                        }.padding(15).background(NexusTheme.panel, in: RoundedRectangle(cornerRadius: 18))
                    }
                    Text("Para a captura da tela inteira, inicie a gravação pelo Controle Central e selecione Nexus Broadcast. A disponibilidade dos quadros varia por app, conteúdo protegido e versão do iOS.")
                        .font(.footnote).foregroundStyle(NexusTheme.muted).padding(14).background(.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 14))
                }.padding(20)
            }.background(NexusTheme.background.ignoresSafeArea()).toolbar(.hidden, for: .navigationBar)
        }
    }
}

struct ActionRow: View {
    let icon: String; let title: String; let detail: String; var accent = false
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon).font(.system(size: 17, weight: .semibold)).foregroundStyle(accent ? NexusTheme.red : .white).frame(width: 42, height: 42).background(accent ? NexusTheme.red.opacity(0.13) : .white.opacity(0.06), in: RoundedRectangle(cornerRadius: 13))
            VStack(alignment: .leading, spacing: 4) { Text(title).font(.subheadline.bold()); Text(detail).font(.caption).foregroundStyle(NexusTheme.muted) }
            Spacer(); Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(NexusTheme.muted)
        }.padding(13).background(NexusTheme.panel, in: RoundedRectangle(cornerRadius: 17))
    }
}

struct StatusTile: View {
    let title: String; let value: String; let icon: String
    var body: some View { VStack(alignment: .leading, spacing: 10) { Label(title, systemImage: icon).font(.caption2.bold()).tracking(0.8).foregroundStyle(NexusTheme.muted); Text(value).font(.footnote.bold()).lineLimit(1).minimumScaleFactor(0.8) }.frame(maxWidth: .infinity, alignment: .leading).padding(14).background(NexusTheme.panel, in: RoundedRectangle(cornerRadius: 16)) }
}

func pageHeader(_ title: String, subtitle: String) -> some View {
    VStack(alignment: .leading, spacing: 6) { Text(title).font(.system(size: 29, weight: .bold, design: .rounded)); Text(subtitle).font(.subheadline).foregroundStyle(NexusTheme.muted) }.frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 8)
}

func sectionTitle(_ title: String, subtitle: String) -> some View {
    VStack(alignment: .leading, spacing: 4) { Text(title).font(.caption.bold()).tracking(1.1).foregroundStyle(NexusTheme.red); Text(subtitle).font(.caption).foregroundStyle(NexusTheme.muted) }
}
