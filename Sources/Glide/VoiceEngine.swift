import AVFoundation

final class VoiceEngine {
    enum Mode { case call, nameOnly }

    var onChunk: ((Data, LoudnessMeter) -> Void)?

    var playing: Bool {
        reclaimIfStuck()
        return queued > 0 || !waiting.isEmpty
    }

    var loudness: Float { min(1, meter.level * 12) }
    var starting: Bool { booting }
    var stalled: Bool {
        guard !booting else { return false }
        guard let live else { return true }
        if !live.engine.isRunning { return true }
        return Date().timeIntervalSince(lastChunk) > 1.5
    }

    private static let playbackFormat = AVAudioFormat(standardFormatWithSampleRate: 24000, channels: 1)!
    private static let work = DispatchQueue(label: "dev.glide.voice", qos: .userInitiated)

    private struct Live {
        let engine: AVAudioEngine
        let player: AVAudioPlayerNode?
        let echoCancelled: Bool
        let token: Int

        func shutDown() {
            engine.inputNode.removeTap(onBus: 0)
            player?.stop()
            engine.stop()
        }
    }

    private var live: Live?
    private var token = 0
    private var booting = false
    private var waiting: [Data] = []
    private var queued = 0
    private var playEpoch = 0
    private var playTouched = Date.distantPast
    private var lastChunk = Date.distantPast
    private var configWatch: NSObjectProtocol?
    private var meter = LoudnessMeter()

    func start(_ mode: Mode, failed: @escaping (Error) -> Void) {
        token += 1
        let current = token
        booting = true
        let deliver = { [weak self] (pcm: Data) in DispatchQueue.main.async { self?.accept(pcm, token: current) } }
        Self.work.async {
            let result = Result { try Self.boot(mode, token: current, deliver: deliver) }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.token == current else { return (try? result.get())?.shutDown() ?? () }
                self.booting = false
                switch result {
                case .success(let next): self.adopt(next, mode: mode)
                case .failure(let error):
                    self.stop()
                    failed(error)
                }
            }
        }
    }

    private func adopt(_ next: Live, mode: Mode) {
        tearDown()
        live = next
        lastChunk = Date()
        configWatch = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: next.engine, queue: .main) { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                self?.reviveIfNeeded(token: next.token, mode: mode)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            self?.reviveIfNeeded(token: next.token, mode: mode)
        }
        let early = waiting
        waiting = []
        early.forEach(play)
    }

    func reviveIfNeeded(token: Int? = nil, mode: Mode) {
        guard !booting, let live, token == nil || live.token == token, !live.engine.isRunning else { return }
        do {
            live.engine.prepare()
            try live.engine.start()
            live.player?.play()
            lastChunk = Date()
        } catch {
            start(mode) { _ in }
        }
    }

    func stop() {
        token += 1
        booting = false
        waiting = []
        tearDown()
    }

    private func tearDown() {
        if let configWatch { NotificationCenter.default.removeObserver(configWatch) }
        configWatch = nil
        playEpoch += 1
        queued = 0
        if let live { Self.work.async { live.shutDown() } }
        live = nil
    }

    private static func boot(_ mode: Mode, token: Int, deliver: @escaping (Data) -> Void) throws -> Live {
        guard mode == .call else { return try boot(token: token, speak: false, echo: false, deliver: deliver) }
        return try (try? boot(token: token, speak: true, echo: true, deliver: deliver))
            ?? boot(token: token, speak: true, echo: false, deliver: deliver)
    }

    private static func boot(token: Int, speak: Bool, echo: Bool, deliver: @escaping (Data) -> Void) throws -> Live {
        let engine = AVAudioEngine()
        let input = engine.inputNode
        if echo {
            try input.setVoiceProcessingEnabled(true)
            input.voiceProcessingOtherAudioDuckingConfiguration = .init(enableAdvancedDucking: false, duckingLevel: .min)
        }
        let player = speak ? AVAudioPlayerNode() : nil
        if let player {
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: playbackFormat)
            engine.connect(engine.mainMixerNode, to: engine.outputNode, format: AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 1))
        }
        guard input.outputFormat(forBus: 0).sampleRate > 0 else {
            throw GlideError("No microphone found")
        }
        let converter = MicResampler()
        input.installTap(onBus: 0, bufferSize: 4800, format: nil) { buffer, _ in
            if let pcm = converter.convert(buffer) { deliver(pcm) }
        }
        let live = Live(engine: engine, player: player, echoCancelled: echo, token: token)
        do {
            engine.prepare()
            try engine.start()
        } catch {
            live.shutDown()
            throw error
        }
        player?.play()
        return live
    }

    private func accept(_ pcm: Data, token: Int) {
        guard let live, live.token == token else { return }
        lastChunk = Date()
        let heard = !live.echoCancelled && playing ? Data(count: pcm.count) : pcm
        meter.ingest(heard)
        onChunk?(heard, meter)
    }

    private func reclaimIfStuck() {
        guard queued > 0, Date().timeIntervalSince(playTouched) > 2 else { return }
        queued = 0
    }

    func play(_ pcm: Data) {
        guard let player = live?.player, live?.engine.isRunning == true else {
            if booting { waiting.append(pcm) }
            return
        }
        let count = pcm.count / 2
        guard count > 0, let buffer = AVAudioPCMBuffer(pcmFormat: Self.playbackFormat, frameCapacity: AVAudioFrameCount(count)) else { return }
        buffer.frameLength = AVAudioFrameCount(count)
        pcm.withUnsafeBytes { raw in
            for i in 0..<count {
                let sample = Int16(littleEndian: raw.loadUnaligned(fromByteOffset: i * 2, as: Int16.self))
                buffer.floatChannelData![0][i] = Float(sample) / 32768
            }
        }
        queued += 1
        playTouched = Date()
        let epoch = playEpoch
        player.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, self.playEpoch == epoch else { return }
                self.queued = max(0, self.queued - 1)
                self.playTouched = Date()
            }
        }
    }

    func hush() {
        playEpoch += 1
        queued = 0
        playTouched = Date()
        waiting = []
        live?.player?.stop()
        if live?.engine.isRunning == true { live?.player?.play() }
    }
}

private final class MicResampler: @unchecked Sendable {
    private static let output = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16000, channels: 1, interleaved: true)!
    private var converter: AVAudioConverter?

    func convert(_ buffer: AVAudioPCMBuffer) -> Data? {
        let rate = buffer.format.sampleRate
        if converter?.inputFormat.sampleRate != rate {
            converter = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1).flatMap { AVAudioConverter(from: $0, to: Self.output) }
        }
        guard let converter, let source = buffer.floatChannelData, buffer.frameLength > 0,
              let mono = AVAudioPCMBuffer(pcmFormat: converter.inputFormat, frameCapacity: buffer.frameLength) else { return nil }
        mono.frameLength = buffer.frameLength
        let stride = buffer.stride
        for i in 0..<Int(buffer.frameLength) { mono.floatChannelData![0][i] = source[0][i * stride] }

        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * Self.output.sampleRate / rate) + 32
        guard let result = AVAudioPCMBuffer(pcmFormat: Self.output, frameCapacity: capacity) else { return nil }
        var fed = false
        var error: NSError?
        converter.convert(to: result, error: &error) { _, status in
            if fed { status.pointee = .noDataNow; return nil }
            fed = true
            status.pointee = .haveData
            return mono
        }
        guard error == nil, result.frameLength > 0 else { return nil }
        return Data(bytes: result.int16ChannelData![0], count: Int(result.frameLength) * 2)
    }
}
