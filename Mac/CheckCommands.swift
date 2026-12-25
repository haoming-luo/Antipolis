import Foundation

@main
struct CheckCommands {
    static func main() {
        precondition(KnownCar.selection("both") == [.original,.second])
        precondition(KnownCar.selection("Amber") == [.second])
        precondition(KnownCar.selection("Blue") == [.original])
        precondition(KnownCar.selection("invalid") == nil)
        for (code,mask) in ["f":1,"b":2,"l":5,"r":9] {
            var test = Measurement(code+":42",now:0)!
            precondition(test.command == CarCommand(mask:mask))
            precondition(test.result(0.1) == nil)
            let count = test.turning ? 45 : 20
            for i in 1...count { precondition(test.refresh(Double(i)/10)) }
            precondition(test.result(Double(count)/10) == Double(count)/10)
            precondition(!test.refresh(Double(count)/10+0.3))
        }
        var over = Measurement("l:1",now:0)!
        for i in 1...100 { precondition(over.refresh(Double(i)/10)) }
        precondition(over.result(10) == nil)
        precondition(Measurement("x:1",now:0) == nil)
        precondition(Measurement("f:",now:0) == nil)
        for invalid in ["0:40","5:30,0:30,10:40","1:17","4:22","1:300,2:30",
                         "0:300,5:205","1:40,0:40","1:40,5:12"] {
            precondition(Shuttle(invalid,now:0,playback:true) == nil)
        }
        var follower = Shuttle("0:40,1:40,9:45,1:40",now:0,playback:true)!
        precondition(follower.duration == 3.3)
        for n in 0..<165 {
            let t = Double(n)/50
            precondition(follower.refresh(t))
            let mask = n<40 ? 0 : (n>=80 && n<125 ? 9 : 1)
            precondition(follower.next(t,gate:MotionGate()) == CarCommand(mask:mask))
        }
        precondition(follower.next(3.3,gate:MotionGate()) == nil)
        precondition(Shuttle("2:20,0:33,5:44",now:0,playback:true) != nil)
        precondition(Shuttle("1:20,0:20,5:44",now:0,playback:true) != nil)
        for bad in ["","2:20","1:30,2:30","1:30,0:31,6:25","1:30,0:32","1:501","4:50","1:40,9:3","1:300,9:210","1:60,0:32,1:60"] {
            precondition(Shuttle(bad,now:0) == nil)
        }
        for dir in [5,9] {
            var plan = Shuttle("1:100,0:32,2:80,0:32,\(dir):55,1:75",now:0)!
            var bridge = MotionGate()
            for (i,mask) in ([1,0,2,0,dir,1] as [Int]).enumerated() {
                let start = [0,100,132,212,244,299][i]
                for n in start..<(start+[100,32,80,32,55,75][i]) {
                    let t = Double(n)/50
                    precondition(plan.refresh(t))
                    precondition(plan.next(t,gate:bridge) == CarCommand(mask:mask))
                    if bridge.drive(CarCommand(mask:mask)!,at:t) != nil { _ = bridge.acknowledge(t) }
                }
            }
            precondition(plan.next(7.48,gate:bridge) == nil)
            precondition(!plan.refresh(8))
        }
        var late = Shuttle("1:30,0:32,10:30,0:32,9:30,1:30",now:0)!
        var waiting = MotionGate()
        _ = waiting.stop(0.6,force:true)
        for i in 1...6 { precondition(late.refresh(Double(i)*0.2)) }
        precondition(late.next(1.24,gate:waiting) == nil)
        precondition(late.next(1.6,gate:MotionGate()) == nil)
        let blue = "GP6WCAR_EXAMPLE_A", amber = "GP6WCAR_EXAMPLE_B"
        precondition(KnownCar(name:blue,blue:blue,amber:amber) == .original)
        precondition(KnownCar(name:amber,blue:blue,amber:amber) == .second)
        precondition(KnownCar(name:blue,blue:"",amber:"") == nil)
        precondition(KnownCar(name:blue,blue:blue,amber:blue) == nil)
        precondition(KnownCar(name:blue+"1",blue:blue,amber:amber) == nil)
        precondition(KnownCar(name:"other",blue:"other",amber:amber) == nil)
        // Rows: neutral, forward, reverse. Columns: centered, left, right.
        let suffixes = [["0000ce","0403d5","0804da"],
                        ["0101d0","05a174","09a279"],
                        ["0202d2","06a377","0aa47c"]]
        for (i, drive) in CarCommand.Drive.allCases.enumerated() {
            for (j, steering) in CarCommand.Steering.allCases.enumerated() {
                let cmd = CarCommand(drive: drive, steering: steering)
                let hex = cmd.frame.map { String(format: "%02x", $0) }.joined()
                precondition(hex == "5a6b0200040201" + suffixes[i][j])
                precondition((cmd.gearTap != nil) == (cmd == .stop))
                print(cmd.drive.rawValue | cmd.steering.rawValue, hex)
            }
        }
        var held = CarCommand(drive: .reverse, steering: .right)
        held.steering = .center
        precondition(held == CarCommand(drive: .reverse))
        held.drive = .neutral
        precondition(held == .stop)
        let tap = CarCommand.stop.gearTap!
        precondition(tap.release == CarCommand.stop.frame)
        let gear = tap.press.map { String(format: "%02x", $0) }.joined()
        precondition(gear == "5a6b020004021040001d")
        print("gear", gear)
        for mask in -1...15 {
            precondition((CarCommand(mask:mask) != nil) == [0,1,2,4,5,6,8,9,10].contains(mask))
        }
        var gate = MotionGate()
        let forward = CarCommand(drive:.forward)
        let left = CarCommand(drive:.forward,steering:.left)
        precondition(gate.drive(forward,at:0) == .drive(forward))
        precondition(gate.gear(0.01) == nil)
        precondition(gate.drive(left,at:0.05) == nil)
        precondition(gate.acknowledge(0.1) == .drive(left))
        precondition(gate.drive(forward,at:0.12) == nil)
        precondition(gate.stop(0.15) == .neutral)
        precondition(gate.acknowledge(0.18) == nil && gate.acknowledge(0.3) == nil && gate.idle)
        precondition(gate.gear(0.4) == .gear && gate.gear(0.41) == nil)
        precondition(gate.acknowledge(0.5) == nil && gate.pump(0.54) == nil)
        precondition(gate.pump(0.56) == .neutral)
        precondition(gate.acknowledge(0.7) == nil && gate.idle)
        precondition(gate.drive(left,at:1) == .drive(left))
        precondition(gate.expired(1.42) && gate.stalled(1.8))
        precondition(gate.acknowledge(1.9) == nil)
        precondition(gate.stop(1.91,force:true) == .neutral)
        precondition(gate.acknowledge(2) == nil)
        precondition(gate.drive(forward,at:3) == .drive(forward))
        precondition(gate.acknowledge(3.1) == nil)
        for tick in 1...119 { precondition(gate.drive(forward,at:3+Double(tick)/10) == nil) }
        precondition(gate.expired(15) && gate.atLimit(15) && !gate.inputLost(15))
        precondition(gate.stop(15) == .neutral)
        precondition(gate.acknowledge(15.15) == nil && gate.idle)
        precondition(gate.drive(forward,at:15.5) == .drive(forward))
        precondition(gate.inputLost(16) && !gate.atLimit(16))
        var failed = MotionGate()
        precondition(failed.drive(forward,at:0) == .drive(forward))
        precondition(failed.drive(left,at:0.03) == nil)
        failed.discardFailedWrite()
        precondition(failed.stop(0.08,force:true) == .neutral)
        precondition(failed.acknowledge(0.2) == nil && failed.idle)
        precondition(failed.drive(forward,at:1) == .drive(forward))
        precondition(failed.stop(1.02) == .neutral)
        failed.discardFailedWrite()
        precondition(failed.stop(1.06,force:true) == nil)
        precondition(failed.acknowledge(1.2) == nil && failed.idle)
        print("MotionGate PASS")
        precondition(Duet(seconds:31,now:0) == nil)
        for seconds in [5,15,30] {
            var score = Duet(seconds:seconds,now:10)!
            precondition(score.end == Double(seconds)+10)
            var gates = [MotionGate(), MotionGate()]
            var active = [0,0], steering = [0,0], longest = [0,0], current = [0,0]
            var solo = [false,false], last = [CarCommand.stop, .stop]
            var pending = [0,0]
            for step in 0..<seconds*100 {
                let t = 10 + Double(step)/100
                if step%5 == 0 { precondition(score.refresh(t)) }
                let pair = score.commands(t)
                for i in 0...1 {
                    if pending[i] == step && step > 0 {
                        precondition(gates[i].acknowledge(t) == nil)
                    }
                    let cmd = pair[i]
                    if cmd != .stop {
                        if pair[1-i] == .stop { solo[i] = true }
                        active[i] += 1
                        if cmd.steering != .center { steering[i] += 1 }
                        current[i] += 1
                        longest[i] = max(longest[i],current[i])
                    } else { current[i] = 0 }
                    precondition(!gates[i].expired(t) && !gates[i].stalled(t))
                    let packet = gates[i].drive(cmd,at:t)
                    if last[i] == cmd { precondition(packet == nil) }
                    else {
                        precondition(packet == (cmd == .stop ? .neutral : .drive(cmd)))
                        pending[i] = step + (i == 0 ? 11 : 24)
                    }
                    last[i] = cmd
                }
            }
            precondition(gates.allSatisfy(\.idle))
            precondition(solo == [seconds>5, seconds>5])
            precondition(longest.min()! >= 210 && steering.min()! > seconds*40)
            print("moving seconds",active.map { Double($0)/100 },"longest",longest.map { Double($0)/100 })
            precondition(!score.refresh(score.end))
            var lost = Duet(seconds:seconds,now:0)!
            precondition(!lost.refresh(0.26) && lost.commands(0.26) == [.stop,.stop])
            print("Duet",seconds,"PASS")
        }
    }
}
