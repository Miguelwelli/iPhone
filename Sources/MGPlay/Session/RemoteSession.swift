//  RemoteSession.swift
//  MGPlay
//
//  High-level session orchestration: session request → ctrl login →
//  stream connection. Published state drives the UI.
//

import Foundation
import Combine
import CoreMedia

enum SessionState: Equatable {
    case idle
    case connecting(String)     // progress message
    case streaming
    case failed(String)
}

final class RemoteSession: ObservableObject {
    @Published var state: SessionState = .idle
    @Published var log: [String] = []
    @Published var statsFps: Int = 0
    @Published var statsBitrateMbps: Double = 0
    @Published var playSeconds: Int = 0
    @Published var needsLoginPin = false
    @Published var loginPinIncorrect = false

    /// Decoded pixel buffers for the video layer (delivered on main thread).
    var onSampleBuffer: ((CMSampleBuffer) -> Void)?

    private var ctrl: PSCtrl?
    private var stream: StreamConnection?
    private let sessionQueue = DispatchQueue(label: "mgplay.session")
    private var playTimer: DispatchSourceTimer?
    private var statsTimer: DispatchSourceTimer?
    private var lastFrameCount = 0
    private var stopped = false

    private var console: PairedConsole!
    private var settings: SessionSettings!
    private var handshakeKey: [UInt8] = []
    private var ecdhKeys: Secp256k1.KeyPair?
    private var sessionId: String = ""
    private var sessionRpcrypt: RPCrypt?

    struct SessionSettings {
        var profile: StreamProfile
        var volume: Float
    }

    // MARK: - Public API

    func start(console: PairedConsole, settings: SessionSettings) {
        self.console = console
        self.settings = settings
        stopped = false
        state = .connecting("Requesting session…")
        sessionQueue.async { [weak self] in
            self?.run()
        }
    }

    func stop() {
        stopped = true
        playTimer?.cancel()
        statsTimer?.cancel()
        stream?.stop()
        ctrl?.disconnect()
        DispatchQueue.main.async {
            self.state = .idle
        }
    }

    func setControllerState(_ s: ControllerState) {
        stream?.setControllerState(s)
    }

    func setVolume(_ v: Float) {
        stream?.setVolume(v)
    }

    func requestIDR() {
        stream?.requestIDR()
    }

    func goHome() {
        ctrl?.goHome()
    }

    func submitLoginPin(_ pin: String) {
        needsLoginPin = false
        ctrl?.sendLoginPin(pin)
    }

    // MARK: - Pipeline

    private func logAppend(_ line: String) {
        DispatchQueue.main.async {
            self.log.append(line)
            if self.log.count > 200 { self.log.removeFirst() }
        }
    }

    private func progress(_ message: String) {
        DispatchQueue.main.async {
            self.state = .connecting(message)
        }
        logAppend(message)
    }

    private func fail(_ message: String) {
        guard !stopped else { return }
        stopped = true
        DispatchQueue.main.async {
            self.state = .failed(message)
        }
        logAppend("Error: \(message)")
    }

    private func run() {
        // 1. Session request → nonce
        progress("Requesting session from \(console.host)…")
        let nonce: [UInt8]
        do {
            nonce = try requestSession()
        } catch {
            self.fail(error.localizedDescription)
            return
        }

        // 2. Auth crypt
        let rpcrypt = RPCrypt.initAuth(target: console.target, nonce: nonce, morning: console.rpKey)
        sessionRpcrypt = rpcrypt

        // 3. Ctrl login
        progress("Logging in…")
        let ctrl = PSCtrl(host: console.host, target: console.target,
                          registKey: console.registKey, rpcrypt: rpcrypt,
                          did: DeviceIdentity.shared.did)
        self.ctrl = ctrl

        let loginSemaphore = DispatchSemaphore(value: 0)
        var loginError: String?
        ctrl.onLoginSuccess = { loginSemaphore.signal() }
        ctrl.onLoginPinRequired = { [weak self] in
            DispatchQueue.main.async { self?.needsLoginPin = true }
        }
        ctrl.onLoginPinIncorrect = { [weak self] in
            DispatchQueue.main.async { self?.loginPinIncorrect = true }
        }
        ctrl.onSessionId = { [weak self] id in
            self?.sessionId = id
            self?.logAppend("Session id received")
        }
        ctrl.onSwitchToStream = { [weak self] in
            self?.logAppend("Console ready to stream")
            self?.startStream()
        }
        ctrl.onClosed = { [weak self] reason in
            guard let self = self, !self.stopped else { return }
            self.fail(reason ?? "Connection to console lost")
        }

        do {
            try ctrl.connectAndLogin()
        } catch {
            fail("Login failed: \(error.localizedDescription)")
            return
        }

        let result = loginSemaphore.wait(timeout: .now() + 8)
        if result == .timedOut {
            if needsLoginPin {
                // Wait longer for the user to type the PIN
                _ = loginSemaphore.wait(timeout: .now() + 60)
            } else {
                fail("Login timed out")
                return
            }
        }
        if stopped { return }

        // 4. Wait a moment for the session id + switch message
        if sessionId.isEmpty {
            sessionId = Self.fallbackSessionId()
        }

        // Some consoles never send 0x34; proceed after a grace period anyway.
        let deadline = Date().addingTimeInterval(3)
        while stream == nil && Date() < deadline && !stopped {
            Thread.sleep(forTimeInterval: 0.1)
        }
        if stream == nil && !stopped {
            startStream()
        }
    }

    private func startStream() {
        guard stream == nil, !stopped else { return }
        progress("Starting video stream…")

        handshakeKey = Bytes.random(count: 16)
        let keys = Secp256k1.generateKeyPair()
        ecdhKeys = keys

        guard let rpcrypt = sessionRpcrypt else { return }
        let conn = StreamConnection(host: console.host,
                                    sessionId: sessionId,
                                    handshakeKey: handshakeKey,
                                    rpcrypt: rpcrypt,
                                    ecdh: keys,
                                    profile: settings.profile)
        conn.onSampleBuffer = { [weak self] sb in
            DispatchQueue.main.async {
                self?.onSampleBuffer?(sb)
            }
        }
        conn.onLog = { [weak self] msg in
            self?.logAppend(msg)
        }
        conn.onFatal = { [weak self] msg in
            self?.fail(msg)
        }
        conn.onVideoHeader = { [weak self] _ in
            self?.logAppend("Video codec configured")
        }
        conn.onFpsChange = { [weak self] fps in
            self?.statsFps = fps
        }
        conn.onPlayTimeLeft = { [weak self] seconds in
            self?.playSeconds = seconds
        }
        stream = conn
        conn.setVolume(settings.volume)
        conn.start()

        DispatchQueue.main.async {
            self.state = .streaming
        }
        startStats()
    }

    private func startStats() {
        let timer = DispatchSource.makeTimerSource(queue: sessionQueue)
        timer.schedule(deadline: .now() + .seconds(1), repeating: .seconds(1))
        timer.setEventHandler { [weak self] in
            guard let self = self, let stream = self.stream else { return }
            let frames = stream.statsVideoFrames
            let delta = frames - self.lastFrameCount
            self.lastFrameCount = frames
            DispatchQueue.main.async {
                if self.statsFps == 0 {
                    self.statsFps = max(0, delta)
                }
                self.statsBitrateMbps = Double(self.settings.profile.bitrateKbps) / 1000.0
            }
        }
        timer.resume()
        statsTimer = timer
    }

    // MARK: - Session request

    private func requestSession() throws -> [UInt8] {
        let tcp = TCPClient()
        try tcp.connect(host: console.host, port: 9295, timeoutMs: 5000)
        defer { tcp.closeConnection() }

        let path = console.target.isPre10 ? "/sce/rp/session" : "/sie/ps4/rp/sess/init"
        // chiaki hex-encodes the regist key only up to its first zero byte
        let keyBytes = console.registKey.prefix { $0 != 0 }
        let keyHex = Bytes.hex(Array(keyBytes))
        let request = """
        GET \(path) HTTP/1.1\r
        Host: \(console.host):9295\r
        User-Agent: remoteplay Windows\r
        Connection: close\r
        Content-Length: 0\r
        RP-Registkey: \(keyHex)\r
        Rp-Version: \(console.target.rpVersionString)\r

        """
        try tcp.sendAll([UInt8](request.utf8))

        var buffer: [UInt8] = []
        var head: (msg: HTTPMessage, consumed: Int)?
        let deadline = Date().addingTimeInterval(5)
        while head == nil && Date() < deadline {
            let chunk = try tcp.recvSome(1500, timeoutMs: 5000)
            buffer.append(contentsOf: chunk)
            head = HTTPParser.parseHead(buffer)
        }
        guard let parsed = head else {
            throw NetError.connectFailed("no session response")
        }
        guard parsed.msg.statusCode == 200,
              let nonceB64 = parsed.msg.header("RP-Nonce"),
              let nonce = Bytes.fromBase64(nonceB64), nonce.count == 16 else {
            throw NetError.connectFailed("session request rejected (HTTP \(parsed.msg.statusCode))")
        }
        return nonce
    }

    private static func fallbackSessionId() -> String {
        let t = Int(Date().timeIntervalSince1970)
        let rand = Bytes.random(count: 48)
        return "\(t)\(Bytes.base64(rand).prefix(64))"
    }
}

/// Persistent device identity (RP-Did) + paired consoles storage.
final class DeviceIdentity {
    static let shared = DeviceIdentity()
    private(set) var did: [UInt8]

    private init() {
        let key = "mgplay.did"
        if let saved = UserDefaults.standard.array(forKey: key) as? [Int], saved.count == 32 {
            did = saved.map { UInt8($0) }
        } else {
            did = Bytes.random(count: 32)
            UserDefaults.standard.set(did.map { Int($0) }, forKey: key)
        }
    }
}
