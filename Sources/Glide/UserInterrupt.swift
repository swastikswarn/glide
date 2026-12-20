import Foundation

struct MouseClaim {
    private static let reach = 40.0
    private static let gap = 0.3
    private static let settle = 1.0

    private var travel = (x: 0.0, y: 0.0)
    private var last = -Double.infinity
    private var armedAt = -Double.infinity

    mutating func beganTask(at now: Double) {
        travel = (0, 0)
        armedAt = now - last < Self.gap ? now + Self.settle : now
    }

    mutating func moved(dx: Double, dy: Double, at now: Double) -> Bool {
        if now - last > Self.gap { travel = (0, 0) }
        last = now
        guard now >= armedAt else { return false }
        travel = (travel.x + dx, travel.y + dy)
        return hypot(travel.x, travel.y) >= Self.reach
    }

    static func allowed(usedHands: Bool, busy: Bool, speaking: Bool) -> Bool {
        usedHands && (busy || !speaking)
    }
}

struct StopLatch {
    enum Cause: String {
        case escape = "The user pressed Esc. Stop and wait."
        case mouse = "The user took the mouse. Stop, leave the screen alone, and wait."
        case typing = "The user stopped you to type. Wait for the typed request."

        var cutsVoice: Bool { self == .escape }
    }

    private static let lateTranscript = 3.0
    private(set) var cause: Cause?
    private var stoppedAt = 0.0
    private var heardSpeech = false
    private var frozen: [String: Cause] = [:]

    mutating func stop(_ cause: Cause, calls: [String], at now: Double) {
        self.cause = cause
        stoppedAt = now
        heardSpeech = false
        for id in calls { frozen[id] = cause }
    }

    mutating func speechStarted() {
        if cause != nil { heardSpeech = true }
    }

    mutating func wordsArrived(at now: Double) {
        if heardSpeech || now - stoppedAt > Self.lateTranscript { cause = nil }
    }

    mutating func clear() { cause = nil }

    func cause(for call: String) -> Cause? { frozen[call] ?? cause }

    mutating func finished(_ ids: [String]) {
        for id in ids { frozen[id] = nil }
    }
}
