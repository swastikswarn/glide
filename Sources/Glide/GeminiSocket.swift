import Foundation

struct ModelCall {
    let id: String
    let name: String
    let args: [String: Any]
}

struct ModelReply {
    let id: String
    let name: String
    var body: [String: Any]
    var screenshot: Data?

    var json: [String: Any] {
        var json: [String: Any] = ["id": id, "name": name, "response": body]
        if let screenshot {
            json["parts"] = [["inlineData": ["mimeType": "image/jpeg", "data": screenshot.base64EncodedString()]]]
        }
        return json
    }
}

struct SocketFailure: Error {
    enum Kind { case invalidKey, billing, modalityRefused, rateLimited, unavailable, timeout, network, unknown }
    let kind: Kind
    let detail: String

    var needsUser: Bool { kind == .invalidKey || kind == .billing }

    var message: String {
        switch kind {
        case .invalidKey: "Gemini rejected the API key."
        case .billing:
            detail.lowercased().contains("credits") ? "Your Gemini credits are used up. Top up in AI Studio." : (detail.isEmpty ? "Gemini Live needs a key with billing enabled." : detail)
        case .modalityRefused: detail
        case .rateLimited: "Gemini rate limit hit. Retrying…"
        case .unavailable: "Gemini is unavailable right now. Retrying…"
        case .timeout: "Gemini took too long to connect. Retrying…"
        case .network: "Can't reach Gemini. Retrying…"
        case .unknown: detail.isEmpty ? "Gemini closed the session. Retrying…" : detail
        }
    }

    static func classify(_ raw: String) -> Kind {
        let text = raw.lowercased()
        func matches(_ pattern: String) -> Bool { text.range(of: pattern, options: .regularExpression) != nil }
        if matches("api[ _]key not valid|invalid api key|api_key_invalid|api key expired|api key not found|unauthenticated|invalid authentication|unregistered callers") { return .invalidKey }
        if matches("response modalit") { return .modalityRefused }
        if matches("rate limit|too many requests|per minute|requests per") { return .rateLimited }
        if matches("quota|resource[ _]exhausted|billing|credits|prepayment|free[ _-]?tier|paid[ _-]?tier|429") { return .billing }
        if matches("unavailable|internal error|try again later|deadline|503|500") { return .unavailable }
        return .unknown
    }
}

enum SocketEvent {
    case ready
    case audio(Data)
    case spoken(String)
    case heard(String)
    case interrupted
    case turnDone
    case calls([ModelCall])
    case callsCancelled([String])
    case resume(String)
    case goAway
    case closed(SocketFailure)
}

struct TurnMemory {
    let heard: String
    let said: String
}

enum ReplyMode: String { case audio = "AUDIO", text = "TEXT" }

final class GeminiSocket: NSObject {
    static let model = "gemini-4-live"
    private static let endpoint = "wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContent"
    private static let setupLimit: TimeInterval = 15

    var onEvent: ((SocketEvent) -> Void)?
    private(set) var ready = false
    private(set) var inputHeld = false

    private var session: URLSession?
    private var task: URLSessionWebSocketTask?
    private var closed = false

    func holdInput() { inputHeld = true }
    func releaseInput() { inputHeld = false }

    func connect(apiKey: String, mode: ReplyMode, voice: SpokenVoice, tools: [[String: Any]], resume: String?) {
        var url = URLComponents(string: Self.endpoint)!
        url.queryItems = [URLQueryItem(name: "key", value: apiKey)]
        let session = URLSession(configuration: .ephemeral, delegate: nil, delegateQueue: .main)
        let task = session.webSocketTask(with: url.url!)
        task.maximumMessageSize = 32 * 1024 * 1024
        self.session = session
        self.task = task
        task.resume()
        listen()
        send(Self.setup(mode: mode, voice: voice, tools: tools, resume: resume))
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.setupLimit) { [weak self] in
            guard let self, !self.ready else { return }
            self.fail(SocketFailure(kind: .timeout, detail: ""))
        }
    }

    static func setup(mode: ReplyMode, voice: SpokenVoice, tools: [[String: Any]], resume: String?) -> [String: Any] {
        var generation: [String: Any] = [
            "responseModalities": [mode.rawValue],
            "mediaResolution": "MEDIA_RESOLUTION_HIGH",
        ]
        if mode == .audio {
            generation["speechConfig"] = ["voiceConfig": ["prebuiltVoiceConfig": ["voiceName": voice.rawValue]]]
        }
        var setup: [String: Any] = [
            "model": "models/\(model)",
            "generationConfig": generation,
            "systemInstruction": ["parts": [["text": SessionPrompt.text]]],
            "tools": tools,
            "realtimeInputConfig": [
                "automaticActivityDetection": [
                    "disabled": false,
                    "startOfSpeechSensitivity": "START_SENSITIVITY_LOW",
                    "endOfSpeechSensitivity": "END_SENSITIVITY_HIGH",
                    "silenceDurationMs": 500,
                ],
            ],
            "inputAudioTranscription": [String: Any](),
            "sessionResumption": resume.map { ["handle": $0] } ?? [String: String](),
            "contextWindowCompression": [
                "triggerTokens": "25000",
                "slidingWindow": ["targetTokens": "12000"],
            ],
        ]
        if mode == .audio { setup["outputAudioTranscription"] = [String: Any]() }
        return ["setup": setup]
    }

    func sendAudio(_ pcm: Data) {
        sendLive(["audio": ["mimeType": "audio/pcm;rate=16000", "data": pcm.base64EncodedString()]])
    }

    func sendHistory(_ turns: [TurnMemory]) {
        guard ready, !turns.isEmpty else { return }
        send(Self.history(turns))
    }

    static func history(_ turns: [TurnMemory]) -> [String: Any] {
        let packed = turns.flatMap { [(role: "user", text: $0.heard), (role: "model", text: $0.said)] }
            .filter { !$0.text.isEmpty }
            .map { ["role": $0.role, "parts": [["text": $0.text]]] as [String: Any] }
        return ["clientContent": ["turns": packed, "turnComplete": false] as [String: Any]]
    }

    func sendText(_ text: String) { sendLive(["text": text]) }
    func endAudio() { sendLive(["audioStreamEnd": true]) }
    func sendFrame(_ jpeg: Data) { sendLive(["video": ["mimeType": "image/jpeg", "data": jpeg.base64EncodedString()]]) }

    func sendReplies(_ replies: [ModelReply]) {
        guard ready else { return }
        send(["toolResponse": ["functionResponses": replies.map(\.json)]])
    }

    private func sendLive(_ input: [String: Any]) {
        guard ready, !inputHeld else { return }
        send(["realtimeInput": input])
    }

    private func send(_ message: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: message), let text = String(data: data, encoding: .utf8) else { return }
        task?.send(.string(text)) { _ in }
    }

    func close() {
        onEvent = nil
        closed = true
        ready = false
        task?.cancel(with: .normalClosure, reason: nil)
        session?.finishTasksAndInvalidate()
        task = nil
        session = nil
    }

    private func fail(_ failure: SocketFailure) {
        guard !closed else { return }
        let handler = onEvent
        close()
        handler?(.closed(failure))
    }

    private func listen() {
        task?.receive { [weak self] result in
            guard let self, !self.closed else { return }
            switch result {
            case .success(let message):
                switch message {
                case .data(let data): self.ingest(data)
                case .string(let text): self.ingest(Data(text.utf8))
                @unknown default: break
                }
                self.listen()
            case .failure:
                self.fail(self.closeFailure())
            }
        }
    }

    private func closeFailure() -> SocketFailure {
        let reason = task?.closeReason.flatMap { String(data: $0, encoding: .utf8) } ?? ""
        if let code = task?.closeCode, code != .invalid {
            return SocketFailure(kind: SocketFailure.classify(reason), detail: reason)
        }
        return SocketFailure(kind: .network, detail: "")
    }

    private func ingest(_ data: Data) {
        guard let message = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return }
        for event in Self.decode(message) {
            if case .ready = event { ready = true }
            if case .calls = event { inputHeld = true }
            onEvent?(event)
        }
    }

    static func decode(_ message: [String: Any]) -> [SocketEvent] {
        var events: [SocketEvent] = []
        if message["setupComplete"] != nil { events.append(.ready) }
        if let content = message["serverContent"] as? [String: Any] {
            if content["interrupted"] as? Bool == true { events.append(.interrupted) }
            if let text = (content["inputTranscription"] as? [String: Any])?["text"] as? String { events.append(.heard(text)) }
            let parts = (content["modelTurn"] as? [String: Any])?["parts"] as? [[String: Any]] ?? []
            for part in parts {
                if let base64 = (part["inlineData"] as? [String: Any])?["data"] as? String, let pcm = Data(base64Encoded: base64) {
                    events.append(.audio(pcm))
                }
                if let text = part["text"] as? String, part["thought"] as? Bool != true { events.append(.spoken(text)) }
            }
            if let text = (content["outputTranscription"] as? [String: Any])?["text"] as? String { events.append(.spoken(text)) }
            if content["turnComplete"] as? Bool == true { events.append(.turnDone) }
        }
        if let calls = (message["toolCall"] as? [String: Any])?["functionCalls"] as? [[String: Any]] {
            events.append(.calls(calls.compactMap { call in
                guard let id = call["id"] as? String, let name = call["name"] as? String else { return nil }
                return ModelCall(id: id, name: name, args: call["args"] as? [String: Any] ?? [:])
            }))
        }
        if let ids = (message["toolCallCancellation"] as? [String: Any])?["ids"] as? [String] {
            events.append(.callsCancelled(ids))
        }
        if let update = message["sessionResumptionUpdate"] as? [String: Any],
           update["resumable"] as? Bool == true,
           let handle = update["newHandle"] as? String, !handle.isEmpty {
            events.append(.resume(handle))
        }
        if message["goAway"] != nil { events.append(.goAway) }
        return events
    }

    static func checkKey(_ key: String) async -> String? {
        var request = URLRequest(url: URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(model)")!)
        request.setValue(key, forHTTPHeaderField: "x-goog-api-key")
        request.timeoutInterval = 10
        do {
            let (data, response) = try await URLSession(configuration: .ephemeral).data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if status == 200 { return nil }
            let body = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            return ((body?["error"] as? [String: Any])?["message"] as? String) ?? "Gemini answered with HTTP \(status)."
        } catch {
            return "Couldn't reach Gemini: \(error.localizedDescription)"
        }
    }
}
