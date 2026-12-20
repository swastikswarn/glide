import AppKit
import Combine
import os

@MainActor
final class SessionController: ObservableObject {
    enum Phase: Equatable {
        case idle
        case hungUp
        case connecting, live
        case failed(String)
    }

    @Published private(set) var phase: Phase = .idle { didSet { refreshMood() } }
    @Published private(set) var micMuted = false
    var onCall: Bool { phase == .live || phase == .connecting }
    private var waiting: Bool { if case .failed = phase { true } else { phase == .hungUp } }

    var onKeyRejected: ((String) -> Void)?
    var onTask: (() -> Void)?

    private let log = Logger(subsystem: "dev.glide.assistant", category: "session")
    private let overlay = CursorLayer()
    private let voice = VoiceEngine()
    private let wake = WakePhrase()
    private lazy var actions = ActionRunner(overlay: overlay)

    private var socket: GeminiSocket?
    private var resumeHandle: String?
    private var memory: [TurnMemory] = []
    private var freshSession = true
    private var failures = 0
    private var reconnectTask: Task<Void, Never>?
    private var reconnectWhenIdle = false
    private var activity: NSObjectProtocol?
    private var hangUpAfterReply = false
    private var announceVoice = false
    private var voiceChangedPending = false
    private var replyMode = ReplyMode.audio
    private var textRejected = false

    private var queue: [[ModelCall]] = []
    private var running: [ModelCall] = []
    private var worker: Task<Void, Never>?
    private var cancelled: Set<String> = []
    private var taskActive = false
    private var usedHands = false
    private var latch = StopLatch()
    private var mouse = MouseClaim()

    private var window = SpeechWindow()
    private var pending: [SpeechWindow.Step] = []
    private var capturing = false
    private var lastStamp: [UInt8] = []
    private var lastFrameAt = Date.distantPast
    private var lastSpeechAt = Date.distantPast

    private var escapeMonitor: Any?
    private var mouseMonitor: Any?
    private var muteTimer: Timer?
    private var micWatch: Timer?
    private var wokenByName = false
    private var typedBuffer: String?

    private var heard = ""
    private var said = ""
    private var saidAt = Date.distantPast
    private var heardFresh = true
    private var saidFresh = true
    private var announceReady = false

    init() {
        voice.onChunk = { [weak self] pcm, meter in
            MainActor.assumeIsolated { self?.heardChunk(pcm, meter) }
        }
        wake.onWake = { [weak self] audio in self?.answerWake(audio) }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if self.waiting { return self.listenForName() }
                guard self.phase == .live || self.phase == .connecting else { return }
                if !self.micMuted { self.startMic() }
                self.openSocket()
            }
        }
    }

    func start(announce: Bool = false) {
        guard Preferences.apiKey != nil else { return }
        stop()
        announceReady = announce
        watchUser()
        startMic()
        watchMic()
        stayAwake()
        failures = 0
        openSocket()
    }

    private func startMic() {
        voice.start(.call) { [weak self] error in self?.fail("Microphone problem: \(error.localizedDescription)") }
    }

    private func watchMic() {
        micWatch?.invalidate()
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.recoverMicIfNeeded() }
        }
        RunLoop.main.add(timer, forMode: .common)
        micWatch = timer
    }

    private func recoverMicIfNeeded() {
        guard onCall, !micMuted, voice.stalled else { return }
        log.info("mic stalled, restarting")
        voice.reviveIfNeeded(mode: .call)
        guard voice.stalled else { return }
        voice.start(.call) { [weak self] error in
            self?.log.error("mic restart: \(error.localizedDescription, privacy: .public)")
        }
    }

    func stop() {
        reconnectTask?.cancel()
        dropSocket()
        voice.stop()
        micWatch?.invalidate()
        micWatch = nil
        endMuteClock()
        typedBuffer = nil
        overlay.hide()
        wake.reset()
        window = SpeechWindow()
        pending = []
        wokenByName = false
        announceVoice = false
        resumeHandle = nil
        memory = []
        (heard, said) = ("", "")
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
        phase = .idle
    }

    private func stayAwake() {
        guard activity == nil else { return }
        activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Listening")
    }

    func hangUp() {
        log.info("hung up")
        let audible = speaking
        stop()
        phase = .hungUp
        if audible { NSSound(named: "Bottle")?.play() }
        listenForName()
    }

    func wakeSettingChanged() {
        if waiting {
            listenForName()
        } else if Preferences.listensForName, !wake.usable, !WakePhrase.denied {
            WakePhrase.requestAccess {}
        }
    }

    private func listenForName() {
        wake.reset()
        guard Preferences.listensForName else { return voice.stop() }
        guard wake.usable else {
            voice.stop()
            if !WakePhrase.denied {
                WakePhrase.requestAccess { [weak self] in
                    guard let self, self.waiting, self.wake.usable else { return }
                    self.listenForName()
                }
            }
            return
        }
        stayAwake()
        voice.start(.nameOnly) { [weak self] error in
            self?.log.error("wake mic: \(error.localizedDescription, privacy: .public)")
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
                guard let self, self.waiting else { return }
                self.listenForName()
            }
        }
    }

    private func answerWake(_ spoken: [Data]) {
        guard waiting else { return }
        window = wake.window
        pending = [.send(spoken)]
        if !window.open { pending += [.send([Data(count: 32000)]), .close] }
        wokenByName = true
        if Preferences.speaksReplies { NSSound(named: "Pop")?.play() }
        watchUser()
        startMic()
        watchMic()
        failures = 0
        openSocket()
    }

    private func watchUser() {
        if mouseMonitor == nil {
            mouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged, .leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] event in
                guard event.cgEvent?.getIntegerValueField(.eventSourceUserData) != MacDriver.stamp else { return }
                MainActor.assumeIsolated { self?.userMovedMouse(event) }
            }
        }
        guard escapeMonitor == nil else { return }
        escapeMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == 53, event.cgEvent?.getIntegerValueField(.eventSourceUserData) != MacDriver.stamp else { return }
            MainActor.assumeIsolated { self?.interrupt(.escape) }
        }
    }

    private func userMovedMouse(_ event: NSEvent) {
        let moving = event.type == .mouseMoved || event.type == .leftMouseDragged
        let claimed = !moving || mouse.moved(dx: event.deltaX, dy: event.deltaY, at: event.timestamp)
        guard claimed, taskActive, latch.cause == nil,
              MouseClaim.allowed(usedHands: usedHands, busy: worker != nil || !queue.isEmpty, speaking: voice.playing || Date().timeIntervalSince(saidAt) < 1) else { return }
        interrupt(.mouse)
        if speaking || saidFresh { overlay.showCaption("It's all yours.", for: 2) }
    }

    func pauseForTyping() {
        if taskActive { interrupt(.typing) }
    }

    func submit(_ text: String) {
        guard onCall else { return }
        typedBuffer = typedBuffer.map { $0 + "\n" + text } ?? text
        if phase == .live { sendTyped() }
    }

    private func sendTyped() {
        let socket = socket
        Task {
            await worker?.value
            await sendFrame()
            guard self.socket === socket, phase == .live, let text = typedBuffer else { return }
            typedBuffer = nil
            latch.clear()
            heard = text
            heardFresh = false
            voice.hush()
            socket?.sendText(text)
        }
    }

    func setMicMuted(_ muted: Bool) {
        guard onCall, muted != micMuted else { return }
        if muted {
            voice.stop()
            window = SpeechWindow()
            socket?.endAudio()
            beginMuteClock()
        } else {
            endMuteClock()
            window = SpeechWindow()
            startMic()
            watchMic()
        }
        voiceOutputChanged()
    }

    private func beginMuteClock() {
        micMuted = true
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.heardChunk(Data(count: 32000), LoudnessMeter()) }
        }
        RunLoop.main.add(timer, forMode: .common)
        muteTimer = timer
    }

    private func endMuteClock() {
        muteTimer?.invalidate()
        muteTimer = nil
        micMuted = false
    }

    private static var uptime: Double { ProcessInfo.processInfo.systemUptime }
    private var speaking: Bool { Preferences.speaksReplies && !micMuted }

    func voiceOutputChanged() {
        if speaking { overlay.hideCaption() } else { voice.hush() }
        saidFresh = true
        if wantedMode != replyMode { reconnectWhenIdle = true }
    }

    func voiceChanged() {
        voiceChangedPending = true
        guard onCall, replyMode == .audio, speaking else { return }
        announceVoice = true
        reconnectWhenIdle = true
    }

    private var wantedMode: ReplyMode { Preferences.speaksReplies || textRejected ? .audio : .text }

    private func dropSocket() {
        socket?.close()
        socket = nil
        queue = []
        worker?.cancel()
        taskActive = false
        latch = StopLatch()
        actions.driver.releaseAll()
        voice.hush()
        reconnectWhenIdle = false
        hangUpAfterReply = false
        heardFresh = true
        saidFresh = true
    }

    private func openSocket() {
        guard let key = Preferences.apiKey else { return }
        reconnectTask?.cancel()
        dropSocket()
        phase = .connecting
        lastStamp = []
        replyMode = wantedMode
        if voiceChangedPending {
            voiceChangedPending = false
            resumeHandle = nil
        }
        freshSession = resumeHandle == nil
        let socket = GeminiSocket()
        self.socket = socket
        socket.onEvent = { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event) }
        }
        socket.connect(apiKey: key, mode: replyMode, voice: Preferences.voice, tools: ActionRunner.declarations, resume: resumeHandle)
    }

    private func fail(_ message: String) {
        stop()
        phase = .failed(message)
        listenForName()
        overlay.showCaption(message, for: 10)
    }

    private func socketClosed(_ failure: SocketFailure) {
        let wasLive = phase == .live
        log.error("session closed: \(failure.detail, privacy: .public)")
        dropSocket()
        if failure.kind == .modalityRefused, replyMode == .text {
            textRejected = true
            return openSocket()
        }
        if failure.needsUser {
            fail(failure.message)
            if failure.kind == .invalidKey { onKeyRejected?(failure.message) }
            return
        }
        if !wasLive { resumeHandle = nil }
        failures += 1
        if failure.kind == .unknown, failures >= 5 {
            fail(failure.detail.isEmpty ? "Gemini keeps closing the session. Check the key's plan in AI Studio." : failure.detail)
            return
        }
        phase = .connecting
        if failures == 2 {
            overlay.hidePointer()
            overlay.showCaption(failure.message, for: 6)
        }
        let delay = failures == 1 ? 0.3 : min(30, pow(2, Double(failures - 1)))
        reconnectTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1e9))
            guard !Task.isCancelled else { return }
            self?.openSocket()
        }
    }

    private func reconnectIfDue() {
        guard reconnectWhenIdle, phase == .live, worker == nil, queue.isEmpty, !voice.playing,
              Date().timeIntervalSince(lastSpeechAt) > 2 else { return }
        openSocket()
    }

    private func handle(_ event: SocketEvent) {
        switch event {
        case .ready:
            phase = .live
            overlay.show()
            if announceReady {
                announceReady = false
                overlay.showCaption("Ready. Just talk to me. Esc stops me.", for: 5)
            }
            if freshSession { socket?.sendHistory(memory) }
            if announceVoice {
                announceVoice = false
                socket?.sendText("(The user just picked this voice for you. Say one short sentence so they can hear it, in the language you have been speaking.)")
            }
            if wokenByName, !wake.heardMore, Date().timeIntervalSince(lastSpeechAt) > 0.5 {
                pending = []
                socket?.sendText("(The user called you by your name and is waiting. Say exactly \"Yes?\" and nothing else.)")
            }
            wokenByName = false
            wake.reset()
            if !pending.isEmpty {
                Task {
                    await sendFrame()
                    let waiting = pending
                    pending = []
                    waiting.forEach(transmit)
                }
            }
            if typedBuffer != nil { sendTyped() }
            let current = socket
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: 30_000_000_000)
                guard let self, let current, self.socket === current else { return }
                self.failures = 0
            }
        case .audio(let pcm):
            if speaking { voice.play(pcm) }
        case .spoken(let text):
            said = saidFresh ? text : said + text
            saidFresh = false
            saidAt = Date()
            heardFresh = true
            if !speaking || replyMode == .text { overlay.showCaption(said) }
        case .heard(let text):
            heard = heardFresh ? text : heard + text
            heardFresh = false
            latch.wordsArrived(at: Self.uptime)
            if worker == nil, Date().timeIntervalSince(lastFrameAt) > 2 { sendFrameSoon() }
        case .interrupted:
            if worker == nil { taskActive = false }
            voice.hush()
            overlay.hideCaption()
            saidFresh = true
        case .turnDone:
            if !saidFresh { memory = (memory + [TurnMemory(heard: heard, said: said)]).suffix(12) }
            saidFresh = true
            heardFresh = true
            if worker == nil, queue.isEmpty {
                taskActive = false
                latch.clear()
                actions.driver.releaseAll()
                resumeAfterTools()
            }
            if !speaking || replyMode == .text { overlay.hideCaption(after: min(15, 3 + Double(said.count) * 0.05)) }
            if hangUpAfterReply { hangUpWhenQuiet() }
        case .calls(let calls):
            saidFresh = true
            heardFresh = true
            if !taskActive {
                taskActive = true
                usedHands = false
                mouse.beganTask(at: Self.uptime)
            }
            queue.append(calls)
            runNext()
        case .callsCancelled(let ids):
            cancelled.formUnion(ids)
            worker?.cancel()
            taskActive = false
            hangUpAfterReply = false
            resumeAfterTools()
        case .resume(let handle):
            resumeHandle = handle
        case .goAway:
            reconnectWhenIdle = true
        case .closed(let failure):
            socketClosed(failure)
        }
    }

    private func heardChunk(_ pcm: Data, _ meter: LoudnessMeter) {
        if waiting { return wake.hear(pcm, sound: meter.heardSound) }
        guard phase == .live || phase == .connecting else { return }
        if wokenByName { wake.hear(pcm, sound: meter.heardSound) }
        let step = window.take(pcm, sound: meter.heardSound)
        if phase == .live, pending.isEmpty {
            if socket?.inputHeld != true { transmit(step) }
        } else if step != .idle, step != .ping, pending.count < 300 {
            pending.append(step)
        }
        if meter.heardSpeech {
            lastSpeechAt = Date()
            latch.speechStarted()
            if worker == nil { sendFrameSoon() }
        }
        refreshMood()
        reconnectIfDue()
    }

    private func transmit(_ step: SpeechWindow.Step) {
        switch step {
        case .send(let chunks): chunks.forEach { socket?.sendAudio($0) }
        case .close: socket?.endAudio()
        case .ping:
            socket?.sendAudio(Data(count: 3200))
            socket?.endAudio()
        case .idle: break
        }
    }

    private func sendFrameSoon() {
        guard phase == .live, !capturing, Date().timeIntervalSince(lastFrameAt) >= 1 else { return }
        Task { await sendFrame() }
    }

    private func sendFrame() async {
        capturing = true
        defer { capturing = false }
        guard let shot = try? await ScreenMap.capture(), worker == nil, socket?.inputHeld != true else { return }
        actions.bounds = shot.bounds
        lastFrameAt = Date()
        let stamp = shot.stamp
        guard ScreenShot.differs(stamp, lastStamp) else { return }
        lastStamp = stamp
        if let jpeg = try? shot.jpeg() { socket?.sendFrame(jpeg) }
    }

    private func runNext() {
        guard worker == nil, !queue.isEmpty, let socket else { return }
        let calls = queue.removeFirst()
        running = calls
        worker = Task { [weak self] in
            await self?.run(calls, for: socket)
            self?.running = []
            self?.worker = nil
            self?.refreshMood()
            self?.runNext()
            self?.resumeAfterTools()
        }
        refreshMood()
    }

    private func run(_ calls: [ModelCall], for socket: GeminiSocket) async {
        let ids = calls.map(\.id)
        var stopped: Bool { ids.contains { latch.cause(for: $0) != nil } }
        if !stopped {
            onTask?()
            if calls.contains(where: { !ActionRunner.lookOnly.contains($0.name) }) { usedHands = true }
        }
        let began = Date()
        var replies: [ModelReply] = []
        var lastTried: ModelCall?
        var failed = false
        for call in calls {
            log.info("tool \(call.name, privacy: .public)")
            if call.name == ActionRunner.hangUp {
                hangUpAfterReply = true
                replies.append(ModelReply(id: call.id, name: call.name, body: ["result": "Hanging up now. If you already said goodbye, say nothing more."]))
                continue
            }
            var body: [String: Any]
            do {
                try Task.checkCancellation()
                if latch.cause(for: call.id) != nil { throw CancellationError() }
                if failed { throw GlideError("Not done, because the step before it failed.") }
                lastTried = call
                body = try await actions.run(call)
            } catch is CancellationError {
                actions.driver.releaseAll()
                body = ["error": "Cancelled"]
            } catch {
                body = ["error": error.localizedDescription]
                failed = true
            }
            replies.append(ModelReply(id: call.id, name: call.name, body: body))
        }

        if !Task.isCancelled, !stopped, let lastTried, let last = calls.last, !ActionRunner.leavesScreen.contains(last.name) {
            do {
                let (shot, facts) = try await actions.observe(after: lastTried)
                lastFrameAt = Date()
                replies[replies.count - 1].screenshot = try shot.jpeg()
                if !facts.isEmpty { replies[replies.count - 1].body["screen"] = facts }
            } catch {
                replies[replies.count - 1].body["screenshot"] = "unavailable: \(error.localizedDescription)"
            }
        }

        defer { latch.finished(ids) }
        guard self.socket === socket else { return }
        var wanted = replies.filter { !cancelled.contains($0.id) }
        cancelled.subtract(ids)
        guard !wanted.isEmpty else { return }
        for i in wanted.indices {
            if let cause = latch.cause(for: wanted[i].id) { wanted[i].body["error"] = cause.rawValue }
        }
        if !heard.isEmpty { wanted[wanted.count - 1].body["user_said"] = heard }
        log.info("took \(Date().timeIntervalSince(began), format: .fixed(precision: 2), privacy: .public) s")
        socket.sendReplies(wanted)
        if queue.isEmpty { releaseInput(on: socket) }
        if hangUpAfterReply {
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: 6_000_000_000)
                guard let self, self.socket === socket, self.hangUpAfterReply else { return }
                self.hangUpWhenQuiet()
            }
        }
    }

    private func resumeAfterTools() {
        guard worker == nil, queue.isEmpty else { return }
        releaseInput(on: socket)
    }

    private func releaseInput(on socket: GeminiSocket?) {
        guard let socket, self.socket === socket, queue.isEmpty else { return }
        recoverMicIfNeeded()
        socket.releaseInput()
        if !window.open { socket.endAudio() }
    }

    private func hangUpWhenQuiet() {
        hangUpAfterReply = false
        let current = socket
        Task { [weak self] in
            while let self, self.socket === current, self.voice.playing { try? await Task.sleep(nanoseconds: 100_000_000) }
            guard let self, let current, self.socket === current else { return }
            self.hangUp()
        }
    }

    private func interrupt(_ cause: StopLatch.Cause) {
        guard taskActive || voice.playing else { return }
        if taskActive {
            latch.stop(cause, calls: (running + queue.joined()).map(\.id), at: Self.uptime)
            worker?.cancel()
        }
        guard cause.cutsVoice else { return }
        voice.hush()
        overlay.hideCaption()
    }

    private func refreshMood() {
        overlay.level = CGFloat(voice.loudness)
        if phase != .live { overlay.mood = .offline }
        else if worker != nil { overlay.mood = .working }
        else if Date().timeIntervalSince(lastSpeechAt) < 0.6 { overlay.mood = .hearing }
        else { overlay.mood = .listening }
    }
}
