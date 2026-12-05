//  Stores.swift
//  MGPlay
//
//  Paired console persistence and user settings.
//

import Foundation
import Combine

// MARK: - Paired console

struct PairedConsole: Identifiable, Codable, Equatable {
    var id: String          // MAC address string
    var nickname: String
    var host: String
    var targetRaw: Int
    var registKey: [UInt8]  // 16 bytes
    var rpKey: [UInt8]      // 16 bytes ("morning")
    var mac: [UInt8]        // 6 bytes

    var target: PS4Target { PS4Target(rawValue: targetRaw) ?? .fw8Plus }

    init(host: String, registered: RegisteredHost) {
        self.id = registered.macString
        self.nickname = registered.nickname
        self.host = host
        self.targetRaw = registered.target.rawValue
        self.registKey = registered.registKey
        self.rpKey = registered.rpKey
        self.mac = registered.mac
    }
}

final class ConsoleStore: ObservableObject {
    @Published var consoles: [PairedConsole] = []

    private let key = "mgplay.consoles"

    init() {
        load()
    }

    func load() {
        if let data = UserDefaults.standard.data(forKey: key),
           let list = try? JSONDecoder().decode([PairedConsole].self, from: data) {
            consoles = list
        }
    }

    func save() {
        if let data = try? JSONEncoder().encode(consoles) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    func add(_ console: PairedConsole) {
        consoles.removeAll { $0.id == console.id }
        consoles.append(console)
        save()
    }

    func remove(_ console: PairedConsole) {
        consoles.removeAll { $0.id == console.id }
        save()
    }

    func updateHost(id: String, host: String) {
        if let idx = consoles.firstIndex(where: { $0.id == id }) {
            consoles[idx].host = host
            save()
        }
    }
}

// MARK: - Settings

enum VideoQualityOption: String, CaseIterable {
    case q720p30 = "720p · 30 FPS"
    case q720p60 = "720p · 60 FPS"
    case q1080p30 = "1080p · 30 FPS"
    case q1080p60 = "1080p · 60 FPS"

    var profile: StreamProfile {
        switch self {
        case .q720p30: return .p720p30
        case .q720p60: return .p720p60
        case .q1080p30: return .p1080p30
        case .q1080p60: return .p1080p60
        }
    }

    var shortLabel: String {
        switch self {
        case .q720p30: return "720p"
        case .q720p60: return "720p"
        case .q1080p30: return "1080p"
        case .q1080p60: return "1080p"
        }
    }
}

enum GameTouchMode: String, CaseIterable {
    case automatic = "Automatic"
    case on = "On"
    case off = "Off"
}

enum ImageProfile: String, CaseIterable {
    case vivid = "Vivid"
    case natural = "Natural"
    case standard = "Standard"
}

final class SettingsStore: ObservableObject {
    // Preferences
    @Published var language: String { didSet { save() } }
    // Experience
    @Published var gamepadOpacity: Double { didSet { save() } }
    @Published var gamepadScale: Double { didSet { save() } }
    @Published var gamepadHapticsEnabled: Bool { didSet { save() } }
    @Published var physicalControllerEnabled: Bool { didSet { save() } }
    // Display / video
    @Published var videoQuality: VideoQualityOption { didSet { save() } }
    @Published var imageProfile: ImageProfile { didSet { save() } }
    @Published var imageIntensity: Double { didSet { save() } }
    @Published var imageSaturation: Double { didSet { save() } }
    @Published var imageContrast: Double { didSet { save() } }
    @Published var imageBrightness: Double { didSet { save() } }
    @Published var fsrEnabled: Bool { didSet { save() } }
    @Published var sharpness: Double { didSet { save() } }
    @Published var fitMode: String { didSet { save() } }
    // Audio
    @Published var volume: Double { didSet { save() } }
    @Published var playWithOtherApps: Bool { didSet { save() } }
    @Published var highQualityBluetooth: Bool { didSet { save() } }
    @Published var micVolume: Double { didSet { save() } }
    @Published var micMode: String { didSet { save() } }
    // Capture
    @Published var gameSoundInClip: Bool { didSet { save() } }
    @Published var micInClip: Bool { didSet { save() } }
    @Published var saveScreenshotsToPhotos: Bool { didSet { save() } }
    // Session
    @Published var showOnScreenIndicator: Bool { didSet { save() } }
    @Published var gameTouch: GameTouchMode { didSet { save() } }
    // Account
    @Published var psnAccountId: String { didSet { save() } }
    @Published var psnOnlineId: String { didSet { save() } }

    private let defaults = UserDefaults.standard

    init() {
        language = defaults.string(forKey: "set.language") ?? "Automatic"
        gamepadOpacity = min(max(defaults.object(forKey: "set.gamepadOpacity") as? Double ?? 75, 20), 100)
        gamepadScale = min(max(defaults.object(forKey: "set.gamepadScale") as? Double ?? 100, 70), 130)
        gamepadHapticsEnabled = defaults.object(forKey: "set.gamepadHaptics") as? Bool ?? true
        physicalControllerEnabled = defaults.object(forKey: "set.physicalController") as? Bool ?? true
        videoQuality = VideoQualityOption(rawValue: defaults.string(forKey: "set.videoQuality") ?? "") ?? .q1080p60
        imageProfile = ImageProfile(rawValue: defaults.string(forKey: "set.imageProfile") ?? "") ?? .vivid
        imageIntensity = defaults.object(forKey: "set.imageIntensity") as? Double ?? 100
        imageSaturation = defaults.object(forKey: "set.imageSaturation") as? Double ?? 100
        imageContrast = defaults.object(forKey: "set.imageContrast") as? Double ?? 100
        imageBrightness = defaults.object(forKey: "set.imageBrightness") as? Double ?? 0
        fsrEnabled = defaults.object(forKey: "set.fsr") as? Bool ?? false
        sharpness = defaults.object(forKey: "set.sharpness") as? Double ?? 0
        fitMode = defaults.string(forKey: "set.fitMode") ?? "Original"
        volume = defaults.object(forKey: "set.volume") as? Double ?? 100
        playWithOtherApps = defaults.object(forKey: "set.playWithOtherApps") as? Bool ?? true
        highQualityBluetooth = defaults.object(forKey: "set.hqBluetooth") as? Bool ?? false
        micVolume = defaults.object(forKey: "set.micVolume") as? Double ?? 100
        micMode = defaults.string(forKey: "set.micMode") ?? "Standard"
        gameSoundInClip = defaults.object(forKey: "set.gameSoundInClip") as? Bool ?? true
        micInClip = defaults.object(forKey: "set.micInClip") as? Bool ?? true
        saveScreenshotsToPhotos = defaults.object(forKey: "set.saveScreenshots") as? Bool ?? false
        showOnScreenIndicator = defaults.object(forKey: "set.onScreenIndicator") as? Bool ?? false
        gameTouch = GameTouchMode(rawValue: defaults.string(forKey: "set.gameTouch") ?? "") ?? .automatic
        psnAccountId = defaults.string(forKey: "set.psnAccountId") ?? ""
        psnOnlineId = defaults.string(forKey: "set.psnOnlineId") ?? ""
    }

    func save() {
        defaults.set(language, forKey: "set.language")
        defaults.set(gamepadOpacity, forKey: "set.gamepadOpacity")
        defaults.set(gamepadScale, forKey: "set.gamepadScale")
        defaults.set(gamepadHapticsEnabled, forKey: "set.gamepadHaptics")
        defaults.set(physicalControllerEnabled, forKey: "set.physicalController")
        defaults.set(videoQuality.rawValue, forKey: "set.videoQuality")
        defaults.set(imageProfile.rawValue, forKey: "set.imageProfile")
        defaults.set(imageIntensity, forKey: "set.imageIntensity")
        defaults.set(imageSaturation, forKey: "set.imageSaturation")
        defaults.set(imageContrast, forKey: "set.imageContrast")
        defaults.set(imageBrightness, forKey: "set.imageBrightness")
        defaults.set(fsrEnabled, forKey: "set.fsr")
        defaults.set(sharpness, forKey: "set.sharpness")
        defaults.set(fitMode, forKey: "set.fitMode")
        defaults.set(volume, forKey: "set.volume")
        defaults.set(playWithOtherApps, forKey: "set.playWithOtherApps")
        defaults.set(highQualityBluetooth, forKey: "set.hqBluetooth")
        defaults.set(micVolume, forKey: "set.micVolume")
        defaults.set(micMode, forKey: "set.micMode")
        defaults.set(gameSoundInClip, forKey: "set.gameSoundInClip")
        defaults.set(micInClip, forKey: "set.micInClip")
        defaults.set(saveScreenshotsToPhotos, forKey: "set.saveScreenshots")
        defaults.set(showOnScreenIndicator, forKey: "set.onScreenIndicator")
        defaults.set(gameTouch.rawValue, forKey: "set.gameTouch")
        defaults.set(psnAccountId, forKey: "set.psnAccountId")
        defaults.set(psnOnlineId, forKey: "set.psnOnlineId")
    }

    /// Parse the configured PSN account id (decimal, hex or base64) into 8 bytes.
    var psnAccountIdBytes: [UInt8]? {
        let s = psnAccountId.trimmingCharacters(in: .whitespaces)
        guard !s.isEmpty else { return nil }
        if s.hasPrefix("0x"), let bytes = Bytes.fromHex(String(s.dropFirst(2))), bytes.count == 8 {
            return bytes
        }
        if s.count == 16, s.allSatisfy({ $0.isHexDigit }), let bytes = Bytes.fromHex(s), bytes.count == 8 {
            return bytes
        }
        if let v = UInt64(s) {
            var out = [UInt8](repeating: 0, count: 8)
            var value = v
            for i in (0..<8).reversed() {
                out[i] = UInt8(value & 0xff)
                value >>= 8
            }
            return out
        }
        if let bytes = Bytes.fromBase64(s), bytes.count == 8 {
            return bytes
        }
        return nil
    }
}
