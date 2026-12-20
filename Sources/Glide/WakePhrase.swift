import AVFoundation
import Speech
import os

@MainActor
final class WakePhrase {
    nonisolated static let name = "Glide"

    var onWake: (([Data]) -> Void)?
    private(set) var window = SpeechWindow()
    private(set) var heardMore = false
    private var awake = false

    private let recognizer: SFSpeechRecognizer? = {
        let locales = Locale.current.region?.identifier == "IN" ? ["en-IN", "en-US"] : ["en-US", "en-IN"]
        return locales.lazy.compactMap { SFSpeechRecognizer(locale: Locale(identifier: $0)) }.first { $0.supportsOnDeviceRecognition }
    }()
    private var current: Pass?
    private var pending: [Pass] = []
    private var lastFailure = -Double.infinity
    private let log = Logger(subsystem: "dev.glide.assistant", category: "wake")

    static var denied: Bool { [.denied, .restricted].contains(SFSpeechRecognizer.authorizationStatus()) }
    var usable: Bool { recognizer != nil && SFSpeechRecognizer.authorizationStatus() == .authorized }

    static func requestAccess(then done: @escaping @MainActor () -> Void) {
        SFSpeechRecognizer.requestAuthorization { _ in DispatchQueue.main.async { done() } }
    }

    func hear(_ chunk: Data, sound: Bool) {
        switch window.take(chunk, sound: sound) {
        case .send(let chunks):
            let pass = current ?? begin()
            for chunk in chunks { pass?.add(chunk, sound: sound) }
            if let pass, pass.seconds > 15 {
                finish()
                let next = begin()
                for chunk in pass.audio.suffix(10) { next?.add(chunk, sound: true) }
            }
        case .close:
            finish()
        case .ping, .idle:
            break
        }
    }

    private func finish() {
        guard let current else { return }
        current.finish()
        pending.append(current)
        self.current = nil
    }

    func reset() {
        (pending + [current].compactMap { $0 }).forEach { $0.cancel() }
        (current, pending) = (nil, [])
        window = SpeechWindow()
        (awake, heardMore) = (false, false)
    }

    private func begin() -> Pass? {
        guard let recognizer, usable, ProcessInfo.processInfo.systemUptime - lastFailure > 1 else { return nil }
        let pass = Pass()
        pass.task = recognizer.recognitionTask(with: pass.request) { [weak self, weak pass] result, error in
            let texts = result?.transcriptions.map(\.formattedString) ?? []
            MainActor.assumeIsolated {
                guard let self, let pass, !pass.done else { return }
                if let error { self.failed(pass, error as NSError) }
                else if result?.isFinal == true { self.pending.removeAll { $0 === pass } }
                guard let rest = texts.lazy.compactMap(Self.wordsAfterName).first else { return }
                self.heardMore = !rest.isEmpty
                guard !self.awake else { return }
                self.awake = true
                self.onWake?(pass.audioFromName)
            }
        }
        current = pass
        return pass
    }

    private func failed(_ pass: Pass, _ error: NSError) {
        pending.removeAll { $0 === pass }
        if error.code != 1110 { log.error("\(error.domain, privacy: .public) \(error.code)") }
        guard current === pass else { return }
        current = nil
        lastFailure = ProcessInfo.processInfo.systemUptime
    }

    nonisolated static func wordsAfterName(in text: String) -> [String]? {
        let greetings: Set = ["hey", "hi", "hello", "ok", "okay", "he", "hay", "oh", "are", "arre", "arey", "play"]
        let words = text.lowercased().split { !$0.isLetter }.map(String.init)
        let soundsLike: Set = [name.lowercased(), "glyde", "glideh"]
        guard let call = words.indices.first(where: {
            $0 == 0 ? words[$0] == name.lowercased() : soundsLike.contains(words[$0]) && greetings.contains(words[$0 - 1])
        }) else { return nil }
        return words[(call + 1)...].filter { !soundsLike.contains($0) && !greetings.contains($0) }
    }

    private final class Pass {
        let request = SFSpeechAudioBufferRecognitionRequest()
        var task: SFSpeechRecognitionTask?
        private(set) var audio: [Data] = []
        private(set) var seconds = 0.0
        private(set) var done = false
        private var lastSound = 0.0
        private static let format = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16000, channels: 1, interleaved: true)!

        init() {
            request.requiresOnDeviceRecognition = true
            request.shouldReportPartialResults = true
            request.taskHint = .search
            request.contextualStrings = ["Hey \(WakePhrase.name)", WakePhrase.name]
        }

        func add(_ chunk: Data, sound: Bool) {
            audio.append(chunk)
            seconds += Double(chunk.count) / 32000
            if sound { lastSound = seconds }
            let frames = AVAudioFrameCount(chunk.count / 2)
            guard frames > 0, let buffer = AVAudioPCMBuffer(pcmFormat: Self.format, frameCapacity: frames) else { return }
            buffer.frameLength = frames
            chunk.withUnsafeBytes { buffer.int16ChannelData![0].update(from: $0.bindMemory(to: Int16.self).baseAddress!, count: Int(frames)) }
            request.append(buffer)
        }

        var audioFromName: [Data] {
            var position = 0.0
            return audio.filter { chunk in
                position += Double(chunk.count) / 32000
                return position > lastSound - 3
            }
        }

        func finish() { request.endAudio() }

        func cancel() {
            done = true
            task?.cancel()
        }
    }
}
