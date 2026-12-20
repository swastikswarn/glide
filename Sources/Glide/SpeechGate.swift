import Foundation

struct LoudnessMeter {
    private(set) var level: Float = 0
    private var floor: Float = 0.005
    private var voicedFor: Double = 0
    private(set) var heardSound = false
    private(set) var heardSpeech = false

    mutating func ingest(_ pcm: Data) {
        let samples = pcm.count / 2
        guard samples > 0 else { return }
        let energy = pcm.withUnsafeBytes { raw -> Float in
            raw.bindMemory(to: Int16.self).reduce(0) { partial, sample in
                let value = Float(sample) / 32768
                return partial + value * value
            }
        }
        let seconds = Double(samples) / 16000
        level = (energy / Float(samples)).squareRoot()
        heardSound = level > max(0.0025, floor * 2)
        voicedFor = level > max(0.008, floor * 3) ? voicedFor + seconds : 0
        heardSpeech = voicedFor >= 0.15
        floor = level < floor ? level : floor + (level - floor) * Float(min(1, seconds * 0.1))
    }
}

struct SpeechWindow {
    enum Step: Equatable {
        case send([Data])
        case close
        case ping
        case idle
    }

    private static let preroll = 0.5
    private static let hangover = 2.0
    private static let pingEvery = 60.0

    private var held: [Data] = []
    private var heldSeconds = 0.0
    private var quietSeconds = 0.0
    private(set) var open = false

    mutating func take(_ chunk: Data, sound: Bool) -> Step {
        let seconds = Double(chunk.count / 2) / 16000
        quietSeconds = sound ? 0 : quietSeconds + seconds
        if open {
            guard quietSeconds >= Self.hangover else { return .send([chunk]) }
            open = false
            quietSeconds = 0
            return .close
        }
        held.append(chunk)
        heldSeconds += seconds
        while heldSeconds > Self.preroll, held.count > 1 {
            heldSeconds -= Double(held.removeFirst().count / 2) / 16000
        }
        if sound {
            defer { held = []; heldSeconds = 0 }
            open = true
            return .send(held)
        }
        if quietSeconds >= Self.pingEvery {
            quietSeconds = 0
            return .ping
        }
        return .idle
    }
}
