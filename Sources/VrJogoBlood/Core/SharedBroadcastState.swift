import Foundation

/// Tiny, low-rate status channel shared through the App Group container.
/// Video frames deliberately stay inside the upload extension process.
enum SharedBroadcastState {
    static let appGroup = "group.com.nexusvrscreen.shared"
    static let statusFile = "broadcast-status.json"
    static let thumbnailFile = "broadcast-thumbnail.jpg"

    struct Snapshot: Codable {
        var isBroadcasting: Bool
        var videoFrames: UInt64
        var lastFrameWidth: Int
        var lastFrameHeight: Int
        var lastFrameIntervalMS: Double
        var lastProcessingMS: Double
        var updatedAt: Date
        var error: String?

        static let idle = Snapshot(isBroadcasting: false, videoFrames: 0,
                                   lastFrameWidth: 0, lastFrameHeight: 0,
                                   lastFrameIntervalMS: 0, lastProcessingMS: 0,
                                   updatedAt: .now)
    }

    static func containerURL() -> URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)
    }

    static func write(_ snapshot: Snapshot) {
        guard let root = containerURL() else { return }
        do {
            let data = try JSONEncoder().encode(snapshot)
            try data.write(to: root.appendingPathComponent(statusFile), options: .atomic)
        } catch {
            NSLog("Nexus shared status write failed: %@", error.localizedDescription)
        }
    }

    static func read() -> Snapshot {
        guard let root = containerURL(),
              let data = try? Data(contentsOf: root.appendingPathComponent(statusFile)),
              let value = try? JSONDecoder().decode(Snapshot.self, from: data) else { return .idle }
        return value
    }
}
