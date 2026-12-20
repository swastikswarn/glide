import AppKit
import Testing
@testable import GlideApp

@Suite struct KeyTableTests {
    @Test func parsesCombos() throws {
        #expect(try KeyTable.parse("cmd+shift+t") == .init(modifiers: ["cmd", "shift"], key: "t"))
        #expect(try KeyTable.parse("Enter") == .init(key: "enter"))
        #expect(try KeyTable.parse("Page Down") == .init(key: "pagedown"))
        #expect(try KeyTable.parse("cmd++") == .init(modifiers: ["cmd", "shift"], key: "="))
        #expect(try KeyTable.parse("cmd+plus") == .init(modifiers: ["cmd", "shift"], key: "="))
        #expect(try KeyTable.parse("shift") == .init(modifiers: ["shift"]))
        #expect(throws: GlideError.self) { try KeyTable.parse("hyper+q") }
        #expect(throws: GlideError.self) { try KeyTable.parse("a+b") }
        #expect(throws: GlideError.self) { try KeyTable.parse("") }
    }

    @Test func everyKeyHasOneName() throws {
        for (one, other) in [("command", "cmd"), ("control+c", "ctrl+c"), ("alt+tab", "option+tab"), ("return", "enter"), ("delete", "backspace"),
                             ("esc", "escape"), ("space bar", "space"), ("arrow_up", "up"), ("cmd+minus", "cmd+-")] {
            #expect(try KeyTable.parse(one) == KeyTable.parse(other), "\(one)")
        }
        #expect(Set(KeyTable.codes.values).count == KeyTable.codes.count)
        #expect(KeyTable.stroke(for: " ")?.code == 49)
    }

    @Test func arrowsAndFunctionKeysCarryHardwareFlags() {
        for key in ["left", "right", "up", "down"] {
            #expect(KeyTable.hardwareFlags(for: KeyTable.codes[key]!) == [.maskSecondaryFn, .maskNumericPad], "\(key)")
        }
        for key in (1...12).map({ "f\($0)" }) + ["home", "end", "pageup", "pagedown", "forwarddelete"] {
            #expect(KeyTable.hardwareFlags(for: KeyTable.codes[key]!) == .maskSecondaryFn, "\(key)")
        }
        for key in ["a", " ", "enter", "backspace", "escape", "tab", "1"] {
            #expect(KeyTable.hardwareFlags(for: KeyTable.codes[key]!).isEmpty, "\(key)")
        }
    }

    @Test func findsTheRealKeyBehindACharacter() throws {
        let star = try #require(KeyTable.stroke(for: "*")), capital = try #require(KeyTable.stroke(for: "Q")), four = try #require(KeyTable.stroke(for: "4"))
        #expect(star.code == 28 && star.shift)
        #expect(capital.code == 12 && capital.shift)
        #expect(four.code == 21 && !four.shift)
        #expect(KeyTable.stroke(for: "न") == nil)
        #expect(KeyTable.stroke(for: "👋") == nil)
    }
}

@Suite struct MouseClaimTests {
    private func moves(x: Double, y: Double, _ now: Double, _ mouse: inout MouseClaim) -> Bool { mouse.moved(dx: x, dy: y, at: now) }

    @Test func reachingForTheMouseCountsAndANudgeDoesNot() {
        var nudge = MouseClaim()
        nudge.beganTask(at: 10)
        #expect(moves(x: 6, y: 3, 11, &nudge) == false)
        #expect(moves(x: 6, y: 3, 11.05, &nudge) == false)
        for i in 0..<500 { #expect(moves(x: i % 2 == 0 ? 3 : -3, y: 0, 12 + Double(i) * 0.01, &nudge) == false) }

        var reach = MouseClaim()
        reach.beganTask(at: 10)
        let took = (0..<10).map { reach.moved(dx: 10, dy: 0, at: 11 + Double($0) * 0.02) }
        #expect(took == [false, false, false, true, true, true, true, true, true, true])
    }

    @Test func movingWhileAskingIsNotTakingOver() {
        var mouse = MouseClaim()
        _ = mouse.moved(dx: 30, dy: 0, at: 9.9)
        mouse.beganTask(at: 10)
        for i in 0..<45 { #expect(moves(x: 10, y: 0, 10 + Double(i) * 0.02, &mouse) == false) }
        let took = (0..<10).map { mouse.moved(dx: 10, dy: 0, at: 11.01 + Double($0) * 0.02) }
        #expect(took.contains(true))
    }

    @Test func explainingLeavesTheMouseToTheUser() {
        func possible(hands: Bool = true, working: Bool = false, talking: Bool = false) -> Bool {
            MouseClaim.allowed(usedHands: hands, busy: working, speaking: talking)
        }
        #expect(possible(working: true))
        #expect(possible())
        #expect(possible(working: true, talking: true))
        #expect(!possible(talking: true))
        #expect(!possible(hands: false, working: true))
    }
}

@Suite struct StopLatchTests {
    @Test func aLateTranscriptDoesNotRestartAStoppedTask() {
        var latch = StopLatch()
        latch.stop(.escape, calls: ["1", "2"], at: 10)
        latch.wordsArrived(at: 10.8)
        #expect(latch.cause == .escape)
        #expect(latch.cause(for: "3") == .escape)
    }

    @Test func aNewRequestEndsTheStopButNotForTheOldCalls() {
        var latch = StopLatch()
        latch.stop(.mouse, calls: ["1", "2"], at: 10)
        latch.speechStarted()
        latch.wordsArrived(at: 11)
        #expect(latch.cause == nil)
        #expect(latch.cause(for: "1") == .mouse)
        #expect(latch.cause(for: "2") == .mouse)
        #expect(latch.cause(for: "3") == nil)
        latch.finished(["1"])
        #expect(latch.cause(for: "1") == nil)

        latch.stop(.escape, calls: [], at: 20)
        latch.wordsArrived(at: 24)
        #expect(latch.cause == nil)
    }

    @Test func onlyEscCutsOffTheVoice() {
        #expect(StopLatch.Cause.escape.cutsVoice)
        #expect(!StopLatch.Cause.mouse.cutsVoice)
        #expect(!StopLatch.Cause.typing.cutsVoice)
    }

    @Test func speechBeforeTheStopDoesNotCount() {
        var latch = StopLatch()
        latch.speechStarted()
        latch.stop(.escape, calls: [], at: 10)
        latch.wordsArrived(at: 10.5)
        #expect(latch.cause == .escape)
    }
}

@Suite struct ScreenSettleTests {
    private func picture(_ shade: UInt8) -> [UInt8] { Array(repeating: shade, count: 48 * 30) }

    private func end(hold: Double = 0.25, limit: Double = 0.7, _ screen: (Double) -> UInt8) -> Double {
        var settle = ScreenSettle(hold: hold, limit: limit, start: picture(0))
        for step in 1...100 {
            let time = Double(step) * 0.05
            if settle.finished(picture(screen(time)), at: time) { return time }
        }
        return .infinity
    }

    @Test func waitsOnlyAsLongAsTheScreenNeeds() {
        #expect(abs(end { $0 < 0.1 ? 0 : 100 } - 0.35) < 0.06)
        #expect(abs(end { _ in 0 } - 0.7) < 0.01)
        #expect(abs(end { UInt8($0 * 1000 / 5) } - 0.7) < 0.01)
        #expect(abs(end { $0 < 0.1 ? 0 : $0 < 0.3 ? 100 : 200 } - 0.55) < 0.06)
    }

    @MainActor @Test func returnGetsTimeToLoadAPage() {
        func wait(_ name: String, _ args: [String: Any] = [:]) -> (hold: Double, limit: Double) {
            ActionRunner.waitPlan(after: ModelCall(id: "1", name: name, args: args))
        }
        let typed = wait("type", ["text": "lo-fi", "press_enter": true])
        #expect(typed == wait("press_key", ["key": "Return"]) && typed == wait("hotkey", ["keys": "cmd+enter"]))
        #expect(wait("type", ["text": "lo-fi"]) == (0.2, 0.7))
        #expect(wait("press_key", ["key": "tab"]) == (0.2, 0.7))
        #expect(end(hold: typed.hold, limit: typed.limit) { $0 < 0.1 ? 0 : $0 < 0.45 ? 100 : 200 } > 0.8)
    }
}

@Suite struct ScreenMapTests {
    @Test func readsTextWithItsPosition() throws {
        let image = NSImage(size: NSSize(width: 1000, height: 600), flipped: true) { rect in
            NSColor.white.setFill(); rect.fill()
            ("Submit order" as NSString).draw(at: NSPoint(x: 700, y: 480), withAttributes: [.font: NSFont.systemFont(ofSize: 30), .foregroundColor: NSColor.black])
            return true
        }
        let cgImage = try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let found = ScreenShot(bounds: .zero, image: cgImage).words()
        let button = try #require(found.first { $0.label.contains("Submit") })
        #expect((750...850).contains(button.x) && (800...870).contains(button.y))
    }

    @Test func reachesEveryCornerAndEdge() {
        for bounds in [CGRect(x: 0, y: 0, width: 1440, height: 900), CGRect(x: -1920, y: 200, width: 1920, height: 1080), CGRect(x: 1440, y: -300, width: 2560, height: 1440)] {
            for dx in [0, 1, 12, bounds.width / 2, bounds.width - 12, bounds.width - 1] {
                for dy in [0, 1, 12, bounds.height / 2, bounds.height - 12, bounds.height - 1] {
                    let real = CGPoint(x: bounds.minX + dx, y: bounds.minY + dy)
                    let seen = ScreenMap.normalized(real, in: bounds)
                    let back = ScreenMap.point(x: Double(seen.x), y: Double(seen.y), in: bounds)
                    #expect(abs(back.x - real.x) <= 2 && abs(back.y - real.y) <= 2, "\(real) came back as \(back)")
                    #expect(bounds.contains(back))
                }
            }
            #expect(ScreenMap.point(x: 1000, y: 1000, in: bounds) == CGPoint(x: bounds.maxX - 1, y: bounds.maxY - 1))
        }
    }

    @Test func staysOutOfHotCornersOnly() {
        let bounds = CGRect(x: 0, y: 0, width: 1440, height: 900)
        func moved(_ x: CGFloat, _ y: CGFloat) -> CGPoint { ScreenMap.avoidCorner(CGPoint(x: x, y: y), in: bounds) }
        #expect(moved(0, 0) == CGPoint(x: 5, y: 5) && moved(1439, 899) == CGPoint(x: 1434, y: 894))
        #expect(moved(1439, 0) == CGPoint(x: 1434, y: 5) && moved(2, 899) == CGPoint(x: 5, y: 894))
        for (x, y) in [(720, 0), (720, 899), (0, 450), (1439, 450), (14, 14), (1426, 886), (700, 300)] as [(CGFloat, CGFloat)] {
            #expect(moved(x, y) == CGPoint(x: x, y: y))
        }
    }

    @Test func mapsCoordinatesOnASecondDisplay() {
        let bounds = CGRect(x: -1920, y: 100, width: 1920, height: 1080)
        #expect(ScreenMap.point(x: 0, y: 0, in: bounds) == CGPoint(x: -1920, y: 100))
        #expect(ScreenMap.point(x: 999, y: 5000, in: bounds) == CGPoint(x: -1, y: 1179))
        let n = ScreenMap.normalized(ScreenMap.point(x: 412, y: 733, in: bounds), in: bounds)
        #expect(n == (412, 733))
    }
}

@Suite struct GeminiSocketTests {
    @Test func screenshotTravelsInsideTheToolResponse() throws {
        let json = ModelReply(id: "1", name: "click", body: ["result": "done"], screenshot: Data([1, 2, 3])).json
        let part = try #require((json["parts"] as? [[String: Any]])?.first?["inlineData"] as? [String: String])
        #expect(part == ["mimeType": "image/jpeg", "data": "AQID"])
        #expect(ModelReply(id: "1", name: "click", body: [:]).json["parts"] == nil)
    }

    @MainActor @Test func setupIsValidJSON() throws {
        let setup = GeminiSocket.setup(mode: .audio, voice: .charon, tools: ActionRunner.declarations, resume: nil)
        #expect(JSONSerialization.isValidJSONObject(setup))
        let body = try #require(setup["setup"] as? [String: Any])
        #expect(body["model"] as? String == "models/gemini-4-live")
        #expect((body["sessionResumption"] as? [String: String])?.isEmpty == true)
        let tools = try #require(body["tools"] as? [[String: Any]])
        #expect(tools.contains { $0["googleSearch"] != nil } == false)
    }

    @Test func parsesSeveralPartsInOneMessage() throws {
        let json = """
        {"serverContent": {"modelTurn": {"parts": [{"inlineData": {"data": "AAAA"}}, {"inlineData": {"data": "AAAA"}}]},
                           "outputTranscription": {"text": "ok"}, "turnComplete": true},
         "toolCall": {"functionCalls": [{"id": "1", "name": "click", "args": {"x": 5, "y": 6}}]}}
        """
        let message = try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        let events = GeminiSocket.decode(message)
        #expect(events.count == 5)
        guard case .calls(let calls) = events[4] else { Issue.record("no tool call"); return }
        #expect(calls[0].args["x"] as? Double == 5)
    }

    @MainActor @Test func realtimeInputWaitsUntilToolsFinish() {
        let socket = GeminiSocket()
        #expect(!socket.inputHeld)
        socket.holdInput()
        #expect(socket.inputHeld)
        socket.releaseInput()
        #expect(!socket.inputHeld)
    }

    @MainActor @Test(.timeLimit(.minutes(1))) func realServerRejectsABadKey() async {
        let socket = GeminiSocket()
        let failure: SocketFailure = await withCheckedContinuation { done in
            socket.onEvent = { if case .closed(let failure) = $0 { done.resume(returning: failure) } }
            socket.connect(apiKey: "not-a-real-key", mode: .audio, voice: .charon, tools: ActionRunner.declarations, resume: nil)
        }
        #expect(failure.kind == .invalidKey)
    }

    @MainActor @Test func modalityFollowsTheRequest() throws {
        func parts(_ mode: ReplyMode) throws -> (modalities: [String]?, hasVoice: Bool, hasTranscript: Bool) {
            let setup = try #require(GeminiSocket.setup(mode: mode, voice: .kore, tools: [], resume: nil)["setup"] as? [String: Any])
            let generation = try #require(setup["generationConfig"] as? [String: Any])
            return (generation["responseModalities"] as? [String], generation["speechConfig"] != nil, setup["outputAudioTranscription"] != nil)
        }
        let json = String(data: try JSONSerialization.data(withJSONObject: GeminiSocket.setup(mode: .audio, voice: .kore, tools: [], resume: nil)), encoding: .utf8)
        #expect(json?.contains(#""voiceName":"Kore""#) == true)
        #expect(try parts(.audio) == (["AUDIO"], true, true))
        #expect(try parts(.text) == (["TEXT"], false, false))
        let events = GeminiSocket.decode(["serverContent": ["modelTurn": ["parts": [["text": "hi"], ["text": "hm", "thought": true]]]]])
        #expect(events.count == 1)
    }

    @Test func historyKeepsRolesAndAsksForNothing() throws {
        let message = GeminiSocket.history([TurnMemory(heard: "hi", said: "hello"), TurnMemory(heard: "", said: "still here")])
        let content = try #require(message["clientContent"] as? [String: Any])
        #expect(content["turnComplete"] as? Bool == false)
        #expect((content["turns"] as? [[String: Any]])?.map { $0["role"] as? String } == ["user", "model", "model"])
    }

    @Test func classifiesFailures() {
        #expect(SocketFailure.classify("Your prepayment credits are depleted. Please go to AI Studio at") == .billing)
        #expect(SocketFailure.classify("The requested combination of response modalities (TEXT) is not supported by the model.") == .modalityRefused)
        #expect(SocketFailure.classify("API key not valid. Please pass a valid API key.") == .invalidKey)
        #expect(SocketFailure.classify("You exceeded your current quota") == .billing)
        #expect(SocketFailure.classify("") == .unknown)
    }
}

@MainActor @Suite struct ActionRunnerTests {
    @Test func everyToolNeedingArgumentsIsHandled() async {
        let runner = ActionRunner(overlay: CursorLayer())
        for function in ActionRunner.functions {
            let name = function["name"] as! String
            guard let parameters = function["parameters"] as? [String: Any], parameters["required"] != nil, name != "wait" else { continue }
            do {
                _ = try await runner.run(ModelCall(id: "1", name: name, args: [:]))
                Issue.record("\(name) ran without its required arguments")
            } catch {
                #expect(!error.localizedDescription.contains("no tool called"), "\(name) is not handled")
            }
        }
    }

    @Test func opensOnlyWebLinks() {
        for bad in ["file:///etc/passwd", "javascript:alert(1)", "ssh://host", "https://"] {
            #expect(throws: GlideError.self) { try MacDriver().openURL(bad) }
        }
    }

    @Test func findsApps() {
        #expect(MacDriver.findApp("Notes")?.lastPathComponent == "Notes.app")
        #expect(MacDriver.findApp("finder")?.lastPathComponent == "Finder.app")
        #expect(MacDriver.findApp("safari") != nil)
        #expect(MacDriver.findApp("no such app at all") == nil)
    }

    @Test func thePointerKeepsUpWhenFramesAreDropped() {
        func left(fps: Double) -> Double { (0..<Int(fps / 10)).reduce(1.0) { rest, _ in rest * (1 - CursorLayer.catchUp(after: 1 / fps)) } }
        #expect(left(fps: 60) < 0.03)
        #expect(abs(left(fps: 60) - left(fps: 20)) < 0.01)
    }

    @Test func captionKeepsTheLatestWords() {
        let text = (0..<200).map { "word\($0)" }.joined(separator: " ")
        let tail = CursorLayer.tail(text)
        #expect(tail.hasPrefix("…word") && tail.hasSuffix("word199") && tail.count <= 281)
    }
}

@Suite struct LoudnessTests {
    private func tone(_ amplitude: Double) -> Data {
        var data = Data()
        for i in 0..<1600 { withUnsafeBytes(of: Int16(sin(Double(i) * 0.2) * amplitude * 32767).littleEndian) { data.append(contentsOf: $0) } }
        return data
    }

    @Test func noticesSpeechOverSilence() {
        var meter = LoudnessMeter()
        func hears(_ amplitude: Double) -> Bool { meter.ingest(tone(amplitude)); return meter.heardSpeech }
        for _ in 0..<20 { #expect(hears(0.001) == false) }
        _ = hears(0.2)
        #expect(hears(0.2))
        #expect(hears(0.001) == false)
    }
}

@Suite struct WakePhraseTests {
    @Test func wakesOnlyWhenCalled() {
        for call in ["Hey Glide", "hey glide YouTube kholo", "Glide open Safari", "so anyway hey Glide what is this", "Arre Glide suno", "Hey Glyde"] {
            #expect(WakePhrase.wordsAfterName(in: call) != nil, "\(call)")
        }
        for other in ["Hey you know what let us order food", "Are June mein chalte hain", "I read about Glide", "play some music", "hey", "", "Juneau is in Alaska", "Hi John", "Do you know", "Hey Juna", "Hey Junaid kal milte hain"] {
            #expect(WakePhrase.wordsAfterName(in: other) == nil, "\(other)")
        }
    }

    @Test func tellsACallFromARequest() {
        for only in ["Hey Glide", "hey glide hey glide", "Glide"] { #expect(WakePhrase.wordsAfterName(in: only) == [], "\(only)") }
        #expect(WakePhrase.wordsAfterName(in: "Hey Glide YouTube kholo") == ["youtube", "kholo"])
    }
}

@Suite struct SpeechWindowTests {
    private let chunk = Data(count: 3200)

    @Test func sendsSoundWithItsLeadInAndStopsAfterSilence() {
        var window = SpeechWindow()
        for _ in 0..<50 { #expect(isIdle(&window, sound: false)) }
        guard case .send(let first) = window.take(chunk, sound: true) else { Issue.record("sound was dropped"); return }
        #expect(first.count == 5)
        for _ in 0..<15 { #expect(sends(&window, sound: false)) }
        #expect(sends(&window, sound: true))
        for _ in 0..<19 { #expect(sends(&window, sound: false)) }
        #expect(window.take(chunk, sound: false) == .close)
        #expect(isIdle(&window, sound: false))
    }

    @Test func keepsAnIdleSessionAlive() {
        var window = SpeechWindow()
        let actions = (0..<1500).map { _ in window.take(chunk, sound: false) }
        #expect(actions.filter { $0 == .ping }.count == 2)
        #expect(actions.filter { $0 != .ping && $0 != .idle }.isEmpty)
    }

    @Test func hearsTheNextSentenceAfterAPause() {
        var window = SpeechWindow()
        #expect(window.take(chunk, sound: true) != .idle)
        for _ in 0..<19 { _ = window.take(chunk, sound: false) }
        #expect(window.take(chunk, sound: false) == .close)
        #expect(!window.open)
        guard case .send = window.take(chunk, sound: true) else { Issue.record("the next sentence was dropped"); return }
        #expect(window.open)
    }

    private func sends(_ window: inout SpeechWindow, sound: Bool) -> Bool {
        if case .send = window.take(chunk, sound: sound) { return true } else { return false }
    }

    private func isIdle(_ window: inout SpeechWindow, sound: Bool) -> Bool {
        window.take(chunk, sound: sound) == .idle
    }
}

@Suite struct LiveMachineTests {
    @Test(.enabled(if: CGPreflightScreenCaptureAccess())) func capturesTheScreen() async throws {
        let shot = try await ScreenMap.capture()
        let image = try #require(NSBitmapImageRep(data: shot.jpeg()))
        #expect(max(image.pixelsWide, image.pixelsHigh) <= 1536)
        #expect(abs(Double(image.pixelsWide) / Double(image.pixelsHigh) - shot.bounds.width / shot.bounds.height) < 0.01)
    }

    @Test(.enabled(if: CGPreflightScreenCaptureAccess())) func peeksAreCheap() async throws {
        let first = try #require(await ScreenMap.peek())
        #expect(first.count == 48 * 30)
        let start = Date()
        _ = await ScreenMap.peek()
        #expect(Date().timeIntervalSince(start) < 0.5)
    }

    @Test(.enabled(if: AXIsProcessTrusted())) func readsElementsOfTheFrontApp() throws {
        let app = try #require(NSWorkspace.shared.frontmostApplication)
        let start = Date()
        let found = ControlTree.read(pid: app.processIdentifier, in: CGDisplayBounds(CGMainDisplayID()))
        #expect(Date().timeIntervalSince(start) < 4)
        #expect(found.allSatisfy { (0...999).contains($0.x) && (0...999).contains($0.y) })
    }
}

@Suite struct PermissionRepairTests {
    @Test func missingCountMatchesTheThreeChecks() {
        let missing = [MacPermissions.microphone, MacPermissions.accessibility, MacPermissions.screen].filter { !$0 }.count
        #expect(MacPermissions.missingCount == missing)
        #expect(MacPermissions.allGranted == (missing == 0))
    }
}
