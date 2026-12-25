import Foundation

enum KnownCar: String {
    case original = "Blue", second = "Amber"

    static func selection(_ id: String) -> [KnownCar]? {
        if id == "both" { return [.original,.second] }
        return KnownCar(rawValue:id).map { [$0] }
    }

    init?(name: String, blue: String = Bundle.main.object(forInfoDictionaryKey: "AntipolisBlue") as? String ?? "",
          amber: String = Bundle.main.object(forInfoDictionaryKey: "AntipolisAmber") as? String ?? "") {
        // Public builds have no paired devices. Never match by prefix alone.
        guard name.hasPrefix("GP6WCAR_"), name.count > 8, blue != amber else { return nil }
        if name == blue { self = .original }
        else if name == amber { self = .second }
        else { return nil }
    }
}

/// Observed R-car states. Encoding only; no Bluetooth side effects.
struct CarCommand: Equatable {
    enum Drive: UInt8, CaseIterable { case neutral = 0, forward = 1, reverse = 2 }
    enum Steering: UInt8, CaseIterable { case center = 0, left = 4, right = 8 }

    var drive: Drive = .neutral
    var steering: Steering = .center
    static let stop = CarCommand()

    private var action: UInt8 {
        switch (drive, steering) {
        case (.neutral, .center): return 0
        case (.forward, .center): return 1
        case (.reverse, .center): return 2
        case (.neutral, .left): return 3
        case (.neutral, .right): return 4
        case (.forward, .left): return 0xA1
        case (.forward, .right): return 0xA2
        case (.reverse, .left): return 0xA3
        case (.reverse, .right): return 0xA4
        }
    }

    private static func encode(_ group: UInt8, _ mask: UInt8, _ code: UInt8) -> Data {
        let bytes: [UInt8] = [0x5A, 0x6B, 2, 0, 4, 2, group, mask, code]
        return Data(bytes + [bytes.reduce(0, &+)])
    }

    var frame: Data {
        Self.encode(1, drive.rawValue | steering.rawValue, action)
    }

    // One-shot toggle: never retry the press or infer the car's current gear.
    // The observed neutral release followed the write acknowledgement by ~52 ms.
    var gearTap: (press: Data, release: Data)? {
        guard self == .stop else { return nil }
        return (Self.encode(0x10, 0x40, 0), Self.stop.frame)
    }
}

extension CarCommand {
    init?(mask: Int) {
        guard (0...10).contains(mask),
              let d = Drive(rawValue: UInt8(mask & 3)),
              let s = Steering(rawValue: UInt8(mask & 12)) else { return nil }
        self.init(drive: d, steering: s)
    }
}


// Each token is a steering state and duration in tenths of a second.
// Capital letters drive forward, lowercase reverses; only '-' requests neutral.
struct Duet {
    static let scores: [Int:[String]] = [
        5: ["L7 F7 R7 -5 r7 f7 l7 -3", "R7 F7 L7 -5 l7 f7 r7 -3"],
        15: ["L8 F6 R16 F6 L8 F8 -42 f8 l8 f6 r16 f6 l8 -4", "-18 R8 F6 L16 F6 R8 F8 -6 f8 r8 f6 l16 f6 r8 -22"],
        30: ["F4 L44 -6 l44 f4 -6 L7 F8 R7 -6 r7 f8 l7 -56 L7 F5 R14 F5 L7 -6 l7 f5 r14 f5 l7 -4", "F4 R44 -6 r44 f4 -56 R7 F8 L7 -6 l7 f8 r7 -6 R7 F5 L14 F5 R7 -6 r7 f5 l14 f5 r7 -4"]
    ]
    private static func decode(_ line: String, seconds: Int) -> [CarCommand]? {
        var frames = [CarCommand]()
        var lastDrive = CarCommand.Drive.neutral
        var rest = 0, moving = 0
        for token in line.split(separator:" ") {
            guard let code = token.first, let ticks = Int(token.dropFirst()), (4...120).contains(ticks)
                    || (code == "-" && (1...120).contains(ticks)) else { return nil }
            if code == "-" {
                rest += ticks
                moving = 0
                frames.append(contentsOf:repeatElement(.stop,count:ticks))
                continue
            }
            let drive: CarCommand.Drive = code.isUppercase ? .forward : .reverse
            let steering: CarCommand.Steering
            switch code.uppercased() {
            case "F": steering = .center
            case "L": steering = .left
            case "R": steering = .right
            default: return nil
            }
            moving += ticks
            guard moving <= 100, lastDrive == .neutral || lastDrive == drive || rest >= 5 else { return nil }
            frames.append(contentsOf:repeatElement(CarCommand(drive:drive,steering:steering),count:ticks))
            lastDrive = drive
            rest = 0
        }
        guard frames.count == seconds * 10, rest >= 3 else { return nil }
        return frames
    }
    let tracks: [[CarCommand]]
    let start: Double
    private(set) var refreshed: Double
    init?(seconds: Int, now: Double) {
        guard let lines = Self.scores[seconds] else { return nil }
        let tracks = lines.compactMap { Self.decode($0,seconds:seconds) }
        guard tracks.count == 2 else { return nil }
        self.tracks = tracks
        start = now
        refreshed = now
    }
    var end: Double { start + Double(tracks[0].count) / 10 }
    func expired(_ now: Double) -> Bool { now >= end || now - refreshed > 0.24 || now < start }
    mutating func refresh(_ now: Double) -> Bool {
        guard !expired(now) else { return false }
        refreshed = now
        return true
    }
    func commands(_ now: Double) -> [CarCommand] {
        guard !expired(now) else { return [.stop,.stop] }
        let index = Int((now-start)*10 + 1e-8)
        guard tracks[0].indices.contains(index) else { return [.stop,.stop] }
        return tracks.map { $0[index] }
    }
}

// Time the interval between issuing drive and neutral, not the BLE replies.
struct Measurement {
    let id: String
    let command: CarCommand
    let start: Double
    private var held: Double
    var elapsed: Double?
    var turning: Bool { command.steering != .center }
    var limit: Double { turning ? 10 : 2 }
    init?(_ id: String, now: Double) {
        let parts = id.split(separator:":",omittingEmptySubsequences:false)
        guard parts.count == 2, UInt64(parts[1]) != nil,
              let mask = ["f":1,"b":2,"l":5,"r":9][String(parts[0])],
              let value = CarCommand(mask:mask) else { return nil }
        self.id = id
        command = value
        start = now
        held = now
    }
    func fresh(_ t: Double) -> Bool { t >= held && t-held <= 0.24 }
    mutating func refresh(_ t: Double) -> Bool {
        guard fresh(t) else { return false }
        held = t
        return true
    }
    func result(_ t: Double) -> Double? {
        let seconds = t-start
        guard fresh(t), seconds >= (turning ? 1.2 : 0.5),
              turning ? seconds < limit : seconds <= limit+0.12 else { return nil }
        return seconds
    }
}

// Run-length encoded drive plan, in 20 ms ticks. Only neutral gaps can
// separate different drive directions. Reject malformed or overlong plans.
struct Shuttle {
    let start: Double
    private var held: Double
    private let frames: [CarCommand]
    var duration: Double { Double(frames.count) / 50 }
    init?(_ score: String, now: Double, playback: Bool = false) {
        guard score.utf8.count <= 512 else { return nil }
        var list = [CarCommand]()
        var last: CarCommand.Drive = .neutral
        var pause = 0, changes = 0
        for item in score.split(separator:",",omittingEmptySubsequences:false) {
            let parts = item.split(separator:":",omittingEmptySubsequences:false)
            guard parts.count == 2, let mask = Int(parts[0]), let ticks = Int(parts[1]),
                  (12...500).contains(ticks), list.count + ticks <= 500,
                  let cmd = CarCommand(mask:mask), list.last != cmd else { return nil }
            if cmd == .stop {
                guard playback ? ticks >= 18 : (last != .neutral && ticks == 32) else { return nil }
                pause = ticks
            } else {
                guard cmd.drive != .neutral, !playback || ticks >= 18 else { return nil }
                if last == .neutral {
                    guard playback || cmd.drive == .forward else { return nil }
                } else if last != cmd.drive {
                    guard playback ? pause >= 32 : pause == 32 else { return nil }
                    changes += 1
                } else if pause != 0 && !playback { return nil }
                last = cmd.drive
                pause = 0
            }
            list.append(contentsOf:repeatElement(cmd,count:ticks))
        }
        guard last != .neutral, pause == 0, changes <= 6 else { return nil }
        frames = list
        start = now
        held = now
    }
    mutating func refresh(_ t: Double) -> Bool {
        guard t >= held, t-held <= 0.24 else { return false }
        held = t
        return true
    }
    func next(_ t: Double, gate: MotionGate) -> CarCommand? {
        guard t >= start, t-held <= 0.24, t-start <= 10 else { return nil }
        let i = Int((t-start)*50 + 1e-8)
        guard frames.indices.contains(i) else { return nil }
        let cmd = frames[i]
        if cmd != .stop && gate.desired.drive != cmd.drive && !gate.idle { return nil }
        return cmd
    }
}

// Only fresh input may start or extend motion. A stop takes priority over queued turns.
struct MotionGate {
    enum Packet: Equatable {
        case drive(CarCommand), neutral, gear
        var bytes: Data {
            switch self {
            case .drive(let cmd): return cmd.frame
            case .neutral: return CarCommand.stop.frame
            case .gear: return CarCommand.stop.gearTap!.press
            }
        }
    }
    private(set) var queue: [(packet: Packet, time: Double)] = []
    private(set) var desired = CarCommand.stop
    private var sent = CarCommand.stop
    private var started = 0.0
    private var heartbeat = 0.0
    private var releaseAt: Double?
    private(set) var shifting = false
    var idle: Bool { queue.isEmpty && !shifting && desired == .stop }
    private mutating func enqueue(_ packet: Packet, _ now: Double) -> Packet {
        queue.append((packet,now))
        return packet
    }
    mutating func stop(_ now: Double, force: Bool = false) -> Packet? {
        let active = desired != .stop || sent != .stop || shifting
        desired = .stop
        sent = .stop
        shifting = false
        releaseAt = nil
        guard (active || force), queue.last?.packet != .neutral else { return nil }
        return enqueue(.neutral, now)
    }
    mutating func gear(_ now: Double) -> Packet? {
        guard idle else { return nil }
        shifting = true
        return enqueue(.gear, now)
    }
    mutating func drive(_ value: CarCommand, at now: Double) -> Packet? {
        if value == .stop { return stop(now) }
        guard !shifting, !expired(now) else { return nil }
        if desired == .stop { started = now }
        heartbeat = now
        desired = value
        return pump(now)
    }
    mutating func acknowledge(_ now: Double) -> Packet? {
        guard !queue.isEmpty else { return nil }
        let done = queue.removeFirst()
        if shifting && done.packet == .gear { releaseAt = now + 0.052 }
        return pump(now)
    }
    mutating func discardFailedWrite() {
        if !queue.isEmpty { queue.removeFirst() }
    }
    func stalled(_ now: Double) -> Bool {
        guard let first = queue.first else { return false }
        return now - first.time > 0.75
    }
    func inputLost(_ now: Double) -> Bool { desired != .stop && now - heartbeat > 0.40 }
    func atLimit(_ now: Double) -> Bool { desired != .stop && now - started >= 12 }
    func expired(_ now: Double) -> Bool { inputLost(now) || atLimit(now) }
    mutating func pump(_ now: Double) -> Packet? {
        if let due = releaseAt, now >= due { return stop(now) }
        guard queue.isEmpty, sent != desired, !expired(now), !shifting else { return nil }
        sent = desired
        return enqueue(.drive(sent), now)
    }
}
