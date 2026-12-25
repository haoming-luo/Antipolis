import Foundation
import CoreBluetooth
import WebKit
#if os(iOS)
import UIKit
#endif

// Both WebKit and our CoreBluetooth manager (queue: .main) call back on the main thread.
@MainActor final class Radio: NSObject, WKScriptMessageHandler, WKNavigationDelegate,
    @preconcurrency CBCentralManagerDelegate, @preconcurrency CBPeripheralDelegate {
    weak var view: WKWebView?
    private var central: CBCentralManager?
    private var found = [String: (device: CBPeripheral, name: String, signal: Int)]()
    private final class Link {
        let car: KnownCar
        let device: CBPeripheral
        var output: CBCharacteristic?
        var gate = MotionGate()
        var primed = false
        var ready = false
        init(_ device: CBPeripheral, _ car: KnownCar) {
            self.device = device
            self.car = car
        }
    }
    // A pair is always ordered Blue, Amber. A single link retains the manual controls.
    private var links = [Link]()
    private var duet: Duet?
    private var tracks = [Shuttle]()
    private var trial: Measurement?
    private var restUntil = 0.0
    private var target: [KnownCar]?
    private var switchingScan = false
    private var lastTick = 0.0
    private enum Phase { case offline, scanning, linking, ready, closing }
    private var phase = Phase.offline
    private var deadline: DispatchWorkItem?
    private var timer: DispatchSourceTimer?
    private var manual = false
    private var session = ""
    private var reason = ""
    private var now: Double { ProcessInfo.processInfo.systemUptime }
    private var active: Bool {
        #if os(iOS)
        return UIApplication.shared.applicationState == .active && view?.window?.windowScene?.activationState == .foregroundActive
        #else
        return view?.window?.isKeyWindow == true
        #endif
    }
    private func publish(_ msg: String, _ extra: [String:Any] = [:]) {
        var info = extra
        info["message"] = msg
        info["ready"] = phase == .ready
        info["session"] = session
        view?.callAsyncJavaScript("window.radioEvent(info)", arguments:["info":info], in:nil, in:.page, completionHandler:nil)
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        cancel()
        webView.reload()
    }
    func userContentController(_ controller: WKUserContentController, didReceive event: WKScriptMessage) {
        guard event.frameInfo.isMainFrame, event.webView === view,
              let page = Bundle.main.url(forResource:"index",withExtension:"html"),
              view?.url?.standardizedFileURL == page.standardizedFileURL,
              let body = event.body as? [String:String], let op = body["op"] else { return }
        let id = body["id"] ?? ""
        switch op {
        case "mode":
            halt()
            manual = id == "manual"
            #if os(iOS)
            OrientationDelegate.setManual(manual, window:view?.window)
            #endif
        case "scan":
            guard active, phase == .offline || phase == .scanning else { return }
            found.removeAll()
            phase = .scanning
            if let c = central { centralManagerDidUpdateState(c) }
            else { central = CBCentralManager(delegate:self, queue:.main) }
        case "connect","pair":
            guard active, phase == .scanning, central?.state == .poweredOn else { return }
            let ids = id.components(separatedBy:",")
            let picked = ids.compactMap { key -> Link? in
                guard let item = found[key], let car = KnownCar(rawValue:item.name) else { return nil }
                return Link(item.device,car)
            }
            guard op == "pair" ? (!manual && ids.count == 2 && picked.map(\.car) == [.original,.second])
                               : (ids.count == 1 && picked.count == 1) else { return }
            central?.stopScan()
            phase = .linking
            links = picked
            publish("正在核对车辆并确认停车…", ["busy":true])
            for l in links { central?.connect(l.device) }
            timeout(15) { [weak self] in self?.shutdown("连接超时，请检查电源和原遥控器。") }
        case "switch":
            guard phase == .ready, body["session"] == session, checkControl(now),
                  let wanted = KnownCar.selection(id), !manual || wanted.count == 1 else { return }
            halt()
            target = wanted
            session = ""
            phase = .linking
            timeout(2) { [weak self] in self?.shutdown("停车未确认，切换已取消。") }
            for l in links where phase == .linking { transmit(l,l.gate.stop(now,force:true)) }
        case "cancel": if phase == .scanning || phase == .linking { cancel() }
        case "disconnect": cancel()
        case "stop": halt()
        case "gear","drive","auto","duet","held","shuttle","keep","playback","measure","pulse","finish":
            let t = now
            guard phase == .ready, body["session"] == session, checkControl(t) else { return }
            guard let time = Double(body["time"] ?? ""), abs(Date().timeIntervalSince1970-time)<0.25 else {
                shutdown("操作消息延迟，已请求停车。")
                return
            }
            if op == "measure" {
                guard !manual, links.count == 1, let l = links.first,
                      tracks.isEmpty, duet == nil, trial == nil, l.gate.idle, t >= restUntil,
                      let sample = Measurement(id,now:t),
                      let packet = l.gate.drive(sample.command,at:t) else {
                    halt()
                    publish("请等车停稳再测。",["sample":id])
                    return
                }
                trial = sample
                transmit(l,packet)
                return
            }
            if op == "pulse" || op == "finish" {
                guard let sample = trial, sample.id == id, sample.elapsed == nil else { return }
                if op == "finish" { finishTrial(t); return }
                if trial?.refresh(t) != true { rejectTrial("计时中断，请重测。") }
                return
            }
            if trial != nil { rejectTrial("操作中断，请重测。"); return }
            if !tracks.isEmpty || op == "playback" || op == "shuttle" || op == "keep" {
                if op == "keep", !tracks.isEmpty {
                    for i in tracks.indices {
                        guard tracks[i].refresh(t) else { endShuttle(); return }
                    }
                    return
                }
                let scores = id.components(separatedBy:"|")
                guard !manual, duet == nil, tracks.isEmpty, !links.isEmpty,
                      scores.count == links.count, links.allSatisfy({ $0.gate.idle }),
                      op == "playback" || (op == "shuttle" && links.count == 1) else {
                    endShuttle(); return
                }
                let plans = scores.compactMap { Shuttle($0,now:t,playback:op == "playback") }
                guard plans.count == links.count else { endShuttle(); return }
                tracks = plans
                lastTick = t
                tick()
                return
            }
            if links.count == 2 {
                guard !manual else { halt();return }
                if op == "duet", duet == nil, links.allSatisfy({ $0.gate.idle }),
                   let seconds = Int(id), let score = Duet(seconds:seconds,now:t) {
                    duet = score
                    lastTick = t
                    tick()
                } else if op == "held", duet?.refresh(t) == true {
                    return
                } else {
                    halt()
                    publish("协同已停止，请重新按住。",["ended":true])
                }
                return
            }
            guard let l = links.first else { return }
            if op == "gear" {
                if manual, l.car == .original { transmit(l,l.gate.gear(now)) }
                return
            }
            guard op == (manual ? "drive" : "auto"), let mask = Int(id), let command = CarCommand(mask:mask),
                  manual || command.drive == .forward else { halt();return }
            transmit(l,l.gate.drive(command, at:t))
        default: break
        }
    }
    private func timeout(_ seconds: Double, _ block: @escaping () -> Void) {
        deadline?.cancel()
        let task = DispatchWorkItem(block:block)
        deadline = task
        DispatchQueue.main.asyncAfter(deadline:.now()+seconds, execute:task)
    }
    func centralManagerDidUpdateState(_ c: CBCentralManager) {
        if c.state == .unknown { return }
        guard c.state == .poweredOn else { close("蓝牙不可用，请检查授权和小车电源。");return }
        guard phase == .scanning else { return }
        c.scanForPeripherals(withServices:nil)
        publish("正在查找 Blue 和 Amber…",["busy":true])
        timeout(10) { [weak self] in
            guard let self, self.phase == .scanning else { return }
            self.central?.stopScan()
            self.list()
        }
    }
    func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral,
                        advertisementData adv: [String:Any], rssi: NSNumber) {
        guard phase == .scanning || switchingScan, let name = adv[CBAdvertisementDataLocalNameKey] as? String ?? p.name,
              let model = KnownCar(name:name) else { return }
        if switchingScan {
            guard phase == .linking, target?.contains(model) == true,
                  !links.contains(where: { $0.car == model }), link(p) == nil else { return }
            found[p.identifier.uuidString] = (p,model.rawValue,rssi.intValue)
            if found.count == 1 {
                timeout(0.8) { [weak self] in self?.joinMissing() }
            }
            return
        }
        found[p.identifier.uuidString] = (p,model.rawValue,rssi.intValue)
        list()
    }
    private func list() {
        let devices = found.map { id, item -> [String:Any] in
            ["id":id,"car":item.name,"name":"小车 · " + item.name,"signal":item.signal]
        }.sorted { ($0["name"] as? String ?? "") < ($1["name"] as? String ?? "") }
        publish(devices.isEmpty ? "未找到小车，请检查电源。" : "确认是你的小车后，点名称连接。", ["devices":devices])
    }
    private func link(_ p: CBPeripheral) -> Link? { links.first { $0.device === p } }
    private func joinMissing() {
        guard phase == .linking, switchingScan, active, let wanted = target else { return }
        switchingScan = false
        central?.stopScan()
        guard found.count == 1, let entry = found.values.first,
              let car = KnownCar(rawValue:entry.name), wanted.contains(car) else {
            target = nil
            announceReady("未找到唯一目标，仍连接原车。")
            return
        }
        let extra = Link(entry.device,car)
        links.append(extra)
        central?.connect(extra.device)
        timeout(12) { [weak self] in self?.shutdown("新车连接超时，请重试。") }
    }
    private func announceReady(_ message: String? = nil) {
        guard phase == .linking, !switchingScan, links.allSatisfy({$0.ready && $0.gate.idle}),
              checkControl(now) else { return }
        if let wanted = target {
            let selected = wanted.compactMap { car in links.first(where: { $0.car == car }) }
            if selected.count < wanted.count {
                switchingScan = true
                found.removeAll()
                central?.scanForPeripherals(withServices:nil)
                publish("已确认停车，正在查找另一辆车…",["busy":true])
                timeout(8) { [weak self] in self?.joinMissing() }
                return
            }
            for l in links where !wanted.contains(l.car) {
                l.device.delegate = nil
                central?.cancelPeripheralConnection(l.device)
            }
            links = selected
            target = nil
        }
        deadline?.cancel()
        phase = .ready
        session = UUID().uuidString
        let label = links.count == 2 ? "双车" : links[0].car.rawValue
        publish(message ?? "已连接 · " + label, ["car":label, "paired":links.count == 2])
    }
    func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) {
        guard link(p) != nil, phase == .linking else { return }
        p.delegate = self
        p.discoverServices([CBUUID(string:"FFF0")])
    }
    func centralManager(_ c: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) {
        if link(p) != nil { shutdown("连接失败，请重试。") }
    }
    func centralManager(_ c: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) {
        if let l = link(p) {
            l.output = nil
            if phase != .closing { shutdown("连接中断，请确认车辆已停。") }
            else { finishClosing() }
        }
    }
    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        guard link(p) != nil, phase == .linking else { return }
        guard error == nil, let s = p.services?.first(where:{$0.uuid.uuidString == "FFF0"}) else { shutdown("车型服务不匹配。");return }
        p.discoverCharacteristics(nil, for:s)
    }
    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
        guard link(p) != nil, phase == .linking else { return }
        guard error == nil, s.uuid.uuidString == "FFF0", let chars = s.characteristics,
              let r = chars.first(where:{$0.uuid.uuidString == "FFF1" && $0.properties.contains([.read,.notify])}),
              let w = chars.first(where:{$0.uuid.uuidString == "FFF2" && $0.properties.contains(.write)}) else {
            shutdown("车型特征不匹配。");return
        }
        link(p)?.output = w
        p.setNotifyValue(true, for:r)
    }
    func peripheral(_ p: CBPeripheral, didUpdateNotificationStateFor r: CBCharacteristic, error: Error?) {
        guard let l = link(p), r.uuid.uuidString == "FFF1" else { return }
        guard error == nil, r.isNotifying else { cancel();return }
        guard phase == .linking else { return }
        guard !l.primed else { return }
        l.primed = true
        if timer == nil {
            let clock = DispatchSource.makeTimerSource(queue:.main)
            clock.schedule(deadline:.now(), repeating:.milliseconds(20))
            clock.setEventHandler { [weak self] in self?.tick() }
            timer = clock
            clock.resume()
        }
        transmit(l,l.gate.stop(now,force:true))
    }
    private func transmit(_ l: Link, _ packet: MotionGate.Packet?) {
        guard let packet else { return }
        guard let w = l.output, l.device.state == .connected else {
            l.output = nil
            if phase != .closing { shutdown("连接丢失，请确认车辆已停。") }
            return
        }
        l.device.writeValue(packet.bytes, for:w, type:.withResponse)
    }
    private func checkControl(_ t: Double) -> Bool {
        guard active else { shutdown("应用已离开前台，已请求停车。");return false }
        if phase == .ready && links.contains(where: { $0.device.state != .connected || $0.output == nil }) {
            shutdown("连接中断，请确认车辆已停。")
            return false
        }
        if links.contains(where: { $0.gate.stalled(t) }) {
            shutdown("蓝牙写入未及时确认，请检查车辆。")
            return false
        }
        if links.contains(where: { $0.gate.inputLost(t) }) {
            shutdown("按住信号中断，已请求停车。")
            return false
        }
        if links.contains(where: { $0.gate.atLimit(t) }) {
            // Ignore stale drive messages until WebKit clears all active touches.
            session = UUID().uuidString
            halt()
            if phase == .ready {
                publish("连续控制已达 12 秒，松手再按可继续。", ["paused":true])
            }
            return false
        }
        return true
    }
    private func rejectTrial(_ message: String) {
        guard let sample = trial else { return }
        halt()
        if phase == .ready { publish(message,["sample":sample.id]) }
    }
    private func finishTrial(_ t: Double) {
        guard let sample = trial, sample.elapsed == nil, let l = links.first else { return }
        guard let duration = sample.result(t) else {
            rejectTrial(t-sample.start >= sample.limit ? "已到时限，请重测。" : "未取得有效用时，请重测。")
            return
        }
        trial?.elapsed = duration
        restUntil = t+0.64
        transmit(l,l.gate.stop(t,force:true))
    }
    private func tick() {
        guard phase == .ready || phase == .linking else { return }
        let t = now
        guard checkControl(t) else { return }
        if let sample = trial, let l = links.first {
            if sample.elapsed != nil { return }
            if !sample.fresh(t) { rejectTrial("按住信号中断，请重测。"); return }
            if t-sample.start >= sample.limit { finishTrial(t); return }
            transmit(l,l.gate.drive(sample.command,at:t))
        } else if !tracks.isEmpty {
            guard t-lastTick <= 0.12, links.count == tracks.count,
                  tracks.contains(where:{ t-$0.start < $0.duration }) else {
                endShuttle()
                return
            }
            lastTick = t
            var commands = [CarCommand]()
            for (plan,l) in zip(tracks,links) {
                if t-plan.start >= plan.duration { commands.append(.stop); continue }
                guard let cmd = plan.next(t,gate:l.gate) else { endShuttle(); return }
                commands.append(cmd)
            }
            for (l,cmd) in zip(links,commands) where phase == .ready {
                transmit(l,l.gate.drive(cmd,at:t))
            }
        } else if let score = duet {
            if score.expired(t) || t-lastTick > 0.15 {
                halt()
                publish("协同已停止",["ended":true])
                return
            }
            lastTick = t
            let pair = score.commands(t)
            // Do not let either car begin a new beat with a pending stop.
            if zip(links,pair).contains(where: { l,cmd in
                cmd != .stop && l.gate.desired == .stop && !l.gate.idle
            }) {
                shutdown("上一次停车未确认，已终止协同。")
                return
            }
            for (l,cmd) in zip(links,pair) where phase == .ready {
                transmit(l,l.gate.drive(cmd,at:t))
            }
        } else {
            for l in links { transmit(l,l.gate.pump(t)) }
        }
    }
    func peripheral(_ p: CBPeripheral, didWriteValueFor w: CBCharacteristic, error: Error?) {
        guard let l = link(p), w === l.output, !l.gate.queue.isEmpty else { return }
        if error != nil {
            l.gate.discardFailedWrite()
            if phase == .closing {
                reason = "停车未确认，请检查电源。"
                finishClosing()
            } else { shutdown("写入失败，请确认车辆已停。") }
            return
        }
        if phase == .ready { _ = checkControl(now) }
        let next = l.gate.acknowledge(now)
        if phase == .ready, l.gate.idle, let sample = trial, let seconds = sample.elapsed {
            trial = nil
            publish("已记录",["sample":sample.id,"seconds":seconds])
            return
        }
        if phase == .closing { finishClosing() }
        else if phase == .linking && l.primed && l.gate.idle {
            l.ready = true
            announceReady()
        } else if phase == .ready {
            if active { transmit(l,next) } else { cancel() }
        }
    }
    private func endShuttle() {
        halt()
        if phase == .ready { publish("动作已停止",["ended":true]) }
    }
    private func halt() {
        if trial != nil { restUntil = now+0.64; trial = nil }
        tracks.removeAll()
        duet = nil
        if phase == .ready {
            for l in links where phase == .ready { transmit(l,l.gate.stop(now)) }
        }
    }
    @objc func cancel() { shutdown("已断开") }
    private func shutdown(_ msg: String) {
        guard phase != .closing else { return }
        guard phase == .ready || phase == .linking else { close(msg);return }
        phase = .closing
        switchingScan = false
        target = nil
        trial = nil
        tracks.removeAll()
        duet = nil
        reason = msg
        timeout(0.9) { [weak self] in self?.close("停车确认超时，请检查车辆。") }
        for l in links where l.primed && l.output != nil {
            transmit(l,l.gate.stop(now,force:true))
        }
        finishClosing()
    }
    private func finishClosing() {
        if phase == .closing && links.allSatisfy({ $0.output == nil || $0.gate.queue.isEmpty }) { close(reason) }
    }
    private func close(_ msg: String) {
        deadline?.cancel()
        timer?.cancel()
        timer = nil
        trial = nil
        tracks.removeAll()
        duet = nil
        let notify = phase != .offline
        phase = .offline
        switchingScan = false
        target = nil
        session = ""
        if central?.state == .poweredOn { central?.stopScan() }
        for l in links {
            l.device.delegate = nil
            if central?.state == .poweredOn { central?.cancelPeripheralConnection(l.device) }
        }
        links.removeAll()
        found.removeAll()
        if notify { publish(msg,["closed":true]) }
    }
}
