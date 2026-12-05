//  Localization.swift
//  Mg Play
//
//  In-app UI language (English / Português), switchable from Settings.
//

import Foundation

enum L10nKey: String {
    case tabHome, tabSettings
    case appTagline, pairedConsoles, noConsoles, noConsolesHint
    case pairConsole, pairAnother, howItWorks, step1, step2, step3
    case connect, playing
    case pairTitle, pairHint, scanning, scanAgain, scanEmpty, scanEmptyHint
    case manualIP, manualIPHint, ipPlaceholder, continueBtn, cancel
    case pairingCode, pinPlaceholder, pinHint
    case psnAccount, accountIdLabel, accountIdHint, onlineIdLabel, onlineIdHint
    case pairNow, pairing, missingAccount
    case settingsTitle, language, general, streaming, videoQuality, videoQualityHint
    case gamepadSection, opacity, size, haptics, physicalController, physicalControllerHint
    case audioSection, playWithOtherApps, playWithOtherAppsHint, hqBluetooth
    case accountSection, signOut, signedOut
    case about, version, aboutText
    case menuTitle, controlsTab, displayTab, sessionTab
    case volume, brightness, fitMode, fitOriginal, fitFill, fitStretch
    case screenshot, recordStart, recordStop, touchControls, onScreenStats
    case psHome, quit
    case ok, errorTitle, close
    case screenshotSaved, recordingStarted, recordingSaved, micNotSupported, notAvailable
    case playTime, videoStats
    case connecting, connectionFailed, sessionEnded
    case languageAuto
}

enum L10n {
    static func code(for setting: String) -> String {
        switch setting {
        case "Português": return "pt"
        case "English": return "en"
        default:
            let preferred = Locale.preferredLanguages.first ?? "en"
            return preferred.hasPrefix("pt") ? "pt" : "en"
        }
    }

    static func t(_ key: L10nKey, language: String) -> String {
        let dict = code(for: language) == "pt" ? pt : en
        return dict[key] ?? en[key] ?? key.rawValue
    }

    static let en: [L10nKey: String] = [
        .tabHome: "Home",
        .tabSettings: "Settings",
        .appTagline: "Play your PS4 anywhere on this device",
        .pairedConsoles: "Consoles",
        .noConsoles: "No console paired yet",
        .noConsolesHint: "Pair your PS4 once to stream its screen and sound to this iPhone.",
        .pairConsole: "Pair PS4",
        .pairAnother: "Pair another console",
        .howItWorks: "How it works",
        .step1: "On your PS4: Settings › Remote Play Connection Settings › Add Device",
        .step2: "Tap Pair PS4 and enter the 8-digit code shown on the console",
        .step3: "Tap your console to start streaming",
        .connect: "Connect",
        .playing: "Connecting…",
        .pairTitle: "Pair PS4",
        .pairHint: "Keep the “Add Device” screen open on your PS4 while pairing.",
        .scanning: "Scanning your network…",
        .scanAgain: "Scan again",
        .scanEmpty: "No console found",
        .scanEmptyHint: "Check that your phone and PS4 are on the same Wi-Fi network, then scan again.",
        .manualIP: "Enter IP address",
        .manualIPHint: "Use this if scanning does not find your PS4",
        .ipPlaceholder: "PS4 IP address (e.g. 192.168.0.10)",
        .continueBtn: "Continue",
        .cancel: "Cancel",
        .pairingCode: "Pairing code",
        .pinPlaceholder: "8-digit code",
        .pinHint: "Shown on the PS4 “Add Device” screen",
        .psnAccount: "PSN account",
        .accountIdLabel: "Account ID (8 bytes)",
        .accountIdHint: "Decimal, hex or base64. Stored only on this device.",
        .onlineIdLabel: "Online ID (old firmware only)",
        .onlineIdHint: "Your PSN name, for firmware below 7.0",
        .pairNow: "Pair now",
        .pairing: "Pairing…",
        .missingAccount: "Enter your PSN Account ID (or Online ID for old firmware).",
        .settingsTitle: "Settings",
        .language: "Language",
        .general: "General",
        .streaming: "Streaming",
        .videoQuality: "Video quality",
        .videoQualityHint: "The regular PS4 tops out at 720p. Pick 1080p for PS4 Pro.",
        .gamepadSection: "Virtual gamepad",
        .opacity: "Button opacity",
        .size: "Button size",
        .haptics: "Haptics",
        .physicalController: "Physical controller",
        .physicalControllerHint: "DualShock 4, DualSense and MFi controllers via Bluetooth.",
        .audioSection: "Audio",
        .playWithOtherApps: "Play with other apps",
        .playWithOtherAppsHint: "Keep music playing while streaming.",
        .hqBluetooth: "High-quality Bluetooth",
        .accountSection: "Account",
        .signOut: "Sign out",
        .signedOut: "Signed out — paired consoles removed",
        .about: "About",
        .version: "Version",
        .aboutText: "An open-source Remote Play client for PS4, inspired by PS Remote Play and Chiaki.",
        .menuTitle: "Session",
        .controlsTab: "Controls",
        .displayTab: "Display",
        .sessionTab: "Session",
        .volume: "Volume",
        .brightness: "Brightness",
        .fitMode: "Fit",
        .fitOriginal: "Original",
        .fitFill: "Fill",
        .fitStretch: "Stretch",
        .screenshot: "Screenshot",
        .recordStart: "Record",
        .recordStop: "Stop recording",
        .touchControls: "Touch on screen",
        .onScreenStats: "On-screen stats",
        .psHome: "PS home",
        .quit: "Quit game",
        .ok: "OK",
        .errorTitle: "Something went wrong",
        .close: "Close",
        .screenshotSaved: "Screenshot saved to Photos",
        .recordingStarted: "Recording started",
        .recordingSaved: "Recording saved to Photos",
        .micNotSupported: "Microphone streaming is not supported yet.",
        .notAvailable: "Not available on this device",
        .playTime: "Play time",
        .videoStats: "Video",
        .connecting: "Connecting…",
        .connectionFailed: "Connection failed",
        .sessionEnded: "Session ended",
        .languageAuto: "Automatic",
    ]

    static let pt: [L10nKey: String] = [
        .tabHome: "Início",
        .tabSettings: "Ajustes",
        .appTagline: "Jogue seu PS4 em qualquer lugar neste aparelho",
        .pairedConsoles: "Consoles",
        .noConsoles: "Nenhum console pareado ainda",
        .noConsolesHint: "Pareie seu PS4 uma vez para transmitir a tela e o som para este iPhone.",
        .pairConsole: "Parear PS4",
        .pairAnother: "Parear outro console",
        .howItWorks: "Como funciona",
        .step1: "No PS4: Ajustes › Config. de Conexão de Jogo Remoto › Adicionar Aparelho",
        .step2: "Toque em Parear PS4 e digite o código de 8 dígitos mostrado no console",
        .step3: "Toque no seu console para começar a transmitir",
        .connect: "Conectar",
        .playing: "Conectando…",
        .pairTitle: "Parear PS4",
        .pairHint: "Mantenha a tela “Adicionar Aparelho” aberta no PS4 durante o pareamento.",
        .scanning: "Procurando na sua rede…",
        .scanAgain: "Procurar de novo",
        .scanEmpty: "Nenhum console encontrado",
        .scanEmptyHint: "Confira se o iPhone e o PS4 estão na mesma rede Wi-Fi e procure de novo.",
        .manualIP: "Digitar endereço IP",
        .manualIPHint: "Use se a busca não encontrar seu PS4",
        .ipPlaceholder: "IP do PS4 (ex.: 192.168.0.10)",
        .continueBtn: "Continuar",
        .cancel: "Cancelar",
        .pairingCode: "Código de pareamento",
        .pinPlaceholder: "Código de 8 dígitos",
        .pinHint: "Mostrado na tela “Adicionar Aparelho” do PS4",
        .psnAccount: "Conta PSN",
        .accountIdLabel: "Account ID (8 bytes)",
        .accountIdHint: "Decimal, hex ou base64. Fica só neste aparelho.",
        .onlineIdLabel: "Online ID (só firmware antigo)",
        .onlineIdHint: "Seu nome na PSN, para firmware abaixo de 7.0",
        .pairNow: "Parear agora",
        .pairing: "Pareando…",
        .missingAccount: "Informe seu PSN Account ID (ou Online ID para firmware antigo).",
        .settingsTitle: "Ajustes",
        .language: "Idioma",
        .general: "Geral",
        .streaming: "Transmissão",
        .videoQuality: "Qualidade do vídeo",
        .videoQualityHint: "O PS4 comum vai até 720p. Escolha 1080p para PS4 Pro.",
        .gamepadSection: "Gamepad virtual",
        .opacity: "Opacidade dos botões",
        .size: "Tamanho dos botões",
        .haptics: "Vibração",
        .physicalController: "Controle físico",
        .physicalControllerHint: "DualShock 4, DualSense e MFi via Bluetooth.",
        .audioSection: "Áudio",
        .playWithOtherApps: "Tocar com outros apps",
        .playWithOtherAppsHint: "Deixa a música tocando durante a transmissão.",
        .hqBluetooth: "Bluetooth de alta qualidade",
        .accountSection: "Conta",
        .signOut: "Sair da conta",
        .signedOut: "Sessão encerrada — consoles pareados removidos",
        .about: "Sobre",
        .version: "Versão",
        .aboutText: "Um cliente de Jogo Remoto open-source para PS4, inspirado no PS Remote Play e no Chiaki.",
        .menuTitle: "Sessão",
        .controlsTab: "Controles",
        .displayTab: "Imagem",
        .sessionTab: "Sessão",
        .volume: "Volume",
        .brightness: "Brilho",
        .fitMode: "Ajuste",
        .fitOriginal: "Original",
        .fitFill: "Preencher",
        .fitStretch: "Esticar",
        .screenshot: "Captura de tela",
        .recordStart: "Gravar",
        .recordStop: "Parar gravação",
        .touchControls: "Toque na tela",
        .onScreenStats: "Status na tela",
        .psHome: "Início do PS",
        .quit: "Sair do jogo",
        .ok: "OK",
        .errorTitle: "Algo deu errado",
        .close: "Fechar",
        .screenshotSaved: "Captura salva nas Fotos",
        .recordingStarted: "Gravação iniciada",
        .recordingSaved: "Gravação salva nas Fotos",
        .micNotSupported: "O microfone ainda não é suportado.",
        .notAvailable: "Não disponível neste aparelho",
        .playTime: "Tempo de jogo",
        .videoStats: "Vídeo",
        .connecting: "Conectando…",
        .connectionFailed: "Falha na conexão",
        .sessionEnded: "Sessão encerrada",
        .languageAuto: "Automático",
    ]
}

extension SettingsStore {
    /// Translate a UI string with the currently selected language.
    func t(_ key: L10nKey) -> String {
        L10n.t(key, language: language)
    }
}
