//  StreamConnection.swift
//  MGPlay
//
//  Orchestrates the Takion streaming session: BIG/BANG handshake with ECDH,
//  stream info exchange, heartbeats, congestion reports and AV routing.
//

import Foundation
import CoreMedia

struct StreamProfile {
    var width: Int
    var height: Int
    var maxFps: Int
    var bitrateKbps: Int

    static let p720p30 = StreamProfile(width: 1280, height: 720, maxFps: 30, bitrateKbps: 5000)
    static let p720p60 = StreamProfile(width: 1280, height: 720, maxFps: 60, bitrateKbps: 10000)
    static let p1080p30 = StreamProfile(width: 1920, height: 1080, maxFps: 30, bitrateKbps: 12000)
    static let p1080p60 = StreamProfile(width: 1920, height: 1080, maxFps: 60, bitrateKbps: 15000)
}

final class StreamConnection {
    static let streamPort: UInt16 = 9296

    // Callbacks (may fire on background threads)
    var onVideoHeader: (([UInt8]) -> Void)?
    var onAudioHeader: (([UInt8]) -> Void)?
    var onSampleBuffer: ((CMSampleBuffer) -> Void)?
    var onLog: ((String) -> Void)?
    var onFatal: ((String) -> Void)?
    var onFpsChange: ((Int) -> Void)?
    var onPlayTimeLeft: ((Int) -> Void)?
    var onServerMessage: ((String) -> Void)?

    private var takion: Takion?
    private let videoReceiver = VideoReceiver()
    private let audioReceiver = AudioReceiver()
    private var feedbackSender: FeedbackSender?

    private let host: String
    private let sessionId: String
    private let handshakeKey: [UInt8]
    private let rpcrypt: RPCrypt
    private let ecdh: Secp256k1.KeyPair
    private let profile: StreamProfile

    private let runQueue = DispatchQueue(label: "mgplay.stream.run")
    private var heartbeatTimer: DispatchSourceTimer?
    private var congestionTimer: DispatchSourceTimer?
    private var stopped = false
    private var packetsReceivedInterval = 0
    private var packetsLostInterval = 0
    private var gkcryptRemote: GKCrypt?

    private(set) var videoWidth: Int = 0
    private(set) var videoHeight: Int = 0

    init(host: String,
         sessionId: String,
         handshakeKey: [UInt8],
         rpcrypt: RPCrypt,
         ecdh: Secp256k1.KeyPair,
         profile: StreamProfile) {
        self.host = host
        self.sessionId = sessionId
        self.handshakeKey = handshakeKey
        self.rpcrypt = rpcrypt
        self.ecdh = ecdh
        self.profile = profile
    }

    // MARK: - Lifecycle

    func start() {
        runQueue.async { [weak self] in
            self?.run()
        }
    }

    func stop() {
        stopped = true
        heartbeatTimer?.cancel()
        congestionTimer?.cancel()
        feedbackSender?.stop()
        videoReceiver.stop()
        audioReceiver.stop()
        try? takion?.sendDisconnect()
    }

    private func run() {
        do {
            onLog?("Connecting stream channel…")
            let sock = UDPSocket()
            try sock.open()
            try sock.connect(host: host, port: Self.streamPort)
            let takion = Takion(sock: sock)
            self.takion = takion

            takion.onControlMessage = { [weak self] _, data in
                self?.handleControlData(data)
            }
            takion.onAVPacket = { [weak self] packet in
                self?.handleAV(packet)
            }

            videoReceiver.onSampleBuffer = { [weak self] sb in
                self?.onSampleBuffer?(sb)
            }
            videoReceiver.onFrameLost = { [weak self] in
                self?.packetsLostInterval &+= 1
                self?.requestIDR()
            }

            // Takion handshake: INIT/COOKIE
            try takion.connect()

            // 1. BIG
            sendBig()

            // 2. Receive loop: BANG + STREAMINFO + AV
            while !stopped {
                _ = try? takion.receiveOnce(timeoutMs: 200)
            }
        } catch {
            if !stopped {
                onFatal?("Stream connection failed: \(error)")
            }
        }
    }

    // MARK: - BIG / BANG / STREAMINFO

    private func launchSpecJSON() -> [UInt8] {
        let handshakeB64 = Bytes.base64(handshakeKey)
        let json = """
        {"sessionId":"sessionId4321","streamResolutions":[{"resolution":{"width":\(profile.width),"height":\(profile.height)},"maxFps":\(profile.maxFps),"score":10}],"network":{"bwKbpsSent":\(profile.bitrateKbps),"bwLoss":0.001000,"mtu":1280,"rtt":10,"ports":[53,2053]},"slotId":1,"appSpecification":{"minFps":30,"minBandwidth":0,"extTitleId":"ps3","version":1,"timeLimit":1,"startTimeout":100,"afkTimeout":100,"afkTimeoutDisconnect":100},"konan":{"ps3AccessToken":"accessToken","ps3RefreshToken":"refreshToken"},"requestGameSpecification":{"model":"bravia_tv","platform":"android","audioChannels":"5.1","language":"sp","acceptButton":"X","connectedControllers":["xinput","ds3","ds4"],"yuvCoefficient":"bt601","videoEncoderProfile":"hw4.1","audioEncoderProfile":"audio1"},"userProfile":{"onlineId":"psnId","npId":"npId","region":"US","languagesUsed":["en","jp"]},"handshakeKey":"\(handshakeB64)"}
        """
        return [UInt8](json.utf8)
    }

    private func sendBig() {
        guard let takion = takion else { return }
        // Launch spec: encrypted with rpcrypt (counter 0) and base64'd (incl. trailing NUL)
        let json = launchSpecJSON()
        let enc = rpcrypt.encrypt(counter: 0, Array(json + [0]))
        let launchSpecB64 = Bytes.base64(enc)

        // ECDH public key + HMAC signature
        let pubKey = ecdh.publicKey
        let sig = Hashing.hmacSHA256(key: handshakeKey, message: pubKey)

        let payload = PBWriter()
        payload.putVarint(PBFieldNum.bigClientVersion, 9)          // takion protocol v9
        payload.putString(PBFieldNum.bigSessionKey, sessionId)
        payload.putString(PBFieldNum.bigLaunchSpec, launchSpecB64)
        payload.putBytes(PBFieldNum.bigEncryptedKey, [0, 0, 0, 0])
        payload.putBytes(PBFieldNum.bigEcdhPubKey, pubKey)
        payload.putBytes(PBFieldNum.bigEcdhSig, sig)

        let msg = TakionMessage.encode(type: .big, payloadField: 2, payload: payload.bytes)
        try? takion.sendBig(Data(msg))
        onLog?("Sent session launch request")
    }

    private func handleBang(_ payload: [UInt8]) {
        let fields = PBReader.parse(payload)
        guard let pubKeyData = fields[PBFieldNum.bangEcdhPubKey]?.data,
              !pubKeyData.isEmpty else {
            onFatal?("Bang without ECDH key")
            return
        }
        let sig = fields[PBFieldNum.bangEcdhSig]?.data ?? []
        _ = sig // signature is informational (chiaki does not verify it either)

        guard let secret = Secp256k1.sharedSecret(privateKey: ecdh.privateKey, remotePublicKey: pubKeyData),
              let local = GKCrypt(handshakeKey: handshakeKey, ecdhSecret: secret, index: 2),
              let remote = GKCrypt(handshakeKey: handshakeKey, ecdhSecret: secret, index: 3) else {
            onFatal?("ECDH failed")
            return
        }
        gkcryptRemote = remote
        takion?.setCrypt(local: local, remote: remote)

        let sender = FeedbackSender(takion: takion!)
        feedbackSender = sender
        sender.start()

        startTimers()
        onLog?("Session keys established")
    }

    private func handleStreamInfo(_ payload: [UInt8]) {
        let fields = PBReader.parse(payload)
        if let resData = fields[PBFieldNum.streamInfoResolution]?.data {
            let resFields = PBReader.parse(resData)
            videoWidth = Int(resFields[PBFieldNum.resolutionWidth]?.varint ?? 0)
            videoHeight = Int(resFields[PBFieldNum.resolutionHeight]?.varint ?? 0)
            if let header = resFields[PBFieldNum.resolutionVideoHeader]?.data, !header.isEmpty {
                videoReceiver.setVideoHeader(header)
                onVideoHeader?(header)
            }
        }
        if let audioHeader = fields[PBFieldNum.streamInfoAudioHeader]?.data, !audioHeader.isEmpty {
            audioReceiver.setAudioHeader(audioHeader)
            onAudioHeader?(audioHeader)
        }
        try? takion?.sendStreamInfoAck()
        onLog?("Streaming \(videoWidth)x\(videoHeight)")
    }

    // MARK: - Incoming

    private func handleControlData(_ msg: Data) {
        // msg = [chunkType, chunkFlags] + chunk payload
        guard msg.count >= 2, msg[0] == 0 else { return } // DATA chunks only
        let data = [UInt8](msg.dropFirst(2))
        let (payloadType, fields) = TakionMessage.decode(data)
        guard let payloadType = payloadType else { return }
        switch payloadType {
        case .bang:
            if let payload = fields[3]?.data {
                handleBang(payload)
            }
        case .streamInfo:
            if let payload = fields[15]?.data {
                handleStreamInfo(payload)
            }
        case .disconnect:
            let payload = fields[10].flatMap { PBReader.parse($0.data) }
            let reason = payload.flatMap { $0[PBFieldNum.disconnectReason].flatMap { String(data: Data($0.data), encoding: .utf8) } }
            stopped = true
            onFatal?(reason ?? "Console disconnected")
        case .fpsChange:
            if let payload = fields[21]?.data {
                let f = PBReader.parse(payload)
                if let fps = f[PBFieldNum.fpsChangeFps]?.varint {
                    DispatchQueue.main.async { self.onFpsChange?(Int(fps)) }
                }
            }
        case .playTimeLeft:
            if let payload = fields[19]?.data {
                let f = PBReader.parse(payload)
                if let t = f[PBFieldNum.playTimeLeft]?.varint {
                    DispatchQueue.main.async { self.onPlayTimeLeft?(Int(t)) }
                }
            }
        case .serverMessage:
            if let payload = fields[20]?.data {
                let f = PBReader.parse(payload)
                if let msg = f[PBFieldNum.serverMessagePayload].flatMap({ String(data: Data($0.data), encoding: .utf8) }) {
                    DispatchQueue.main.async { self.onServerMessage?(msg) }
                }
            }
        default:
            break
        }
    }

    private func handleAV(_ rawPacket: TakionAVPacket) {
        packetsReceivedInterval &+= 1
        var data = rawPacket.data
        // Decrypt payload at key_pos + 16 with the remote key stream
        gkcryptRemote?.applyKeyStream(keyPos: rawPacket.keyPos + 16, data: &data)
        let packet = TakionAVPacket(isVideo: rawPacket.isVideo,
                                    packetIndex: rawPacket.packetIndex,
                                    frameIndex: rawPacket.frameIndex,
                                    unitIndex: rawPacket.unitIndex,
                                    unitsInFrameTotal: rawPacket.unitsInFrameTotal,
                                    unitsInFrameFEC: rawPacket.unitsInFrameFEC,
                                    codec: rawPacket.codec,
                                    keyPos: rawPacket.keyPos,
                                    data: data)
        if packet.isVideo {
            videoReceiver.push(packet)
        } else {
            audioReceiver.push(packet)
        }
    }

    // MARK: - Outgoing helpers

    private func startTimers() {
        let hb = DispatchSource.makeTimerSource(queue: runQueue)
        hb.schedule(deadline: .now() + 1.0, repeating: 1.0)
        hb.setEventHandler { [weak self] in
            guard let self = self, !self.stopped else { return }
            try? self.takion?.sendHeartbeat()
        }
        hb.resume()
        heartbeatTimer = hb

        // Congestion reports every 200ms with per-interval counters
        let cg = DispatchSource.makeTimerSource(queue: runQueue)
        cg.schedule(deadline: .now() + .milliseconds(200), repeating: .milliseconds(200))
        cg.setEventHandler { [weak self] in
            guard let self = self, !self.stopped else { return }
            let received = UInt16(truncatingIfNeeded: self.packetsReceivedInterval)
            let lost = UInt16(truncatingIfNeeded: self.packetsLostInterval)
            self.packetsReceivedInterval = 0
            self.packetsLostInterval = 0
            guard received > 0 || lost > 0 else { return }
            self.takion?.sendCongestion(received: received, lost: lost)
        }
        cg.resume()
        congestionTimer = cg
    }

    func setControllerState(_ state: ControllerState) {
        feedbackSender?.setControllerState(state)
    }

    func requestIDR() {
        try? takion?.sendIdrRequest()
    }

    func setVolume(_ v: Float) {
        audioReceiver.volume = v
    }

    var statsVideoFrames: Int { videoReceiver.framesDecoded }
}
