import Foundation

/// What `AppModel` sends commands to: an ATEM on the network, or the simulated one in the demo.
protocol SwitcherLink: AnyObject {
    func start()
    func stop()
    func send(_ commands: [AtemCommand])
}

extension AtemSocket: SwitcherLink {}

/// A simulated four-input switcher, for trying Switch Board without an ATEM. It takes the same
/// commands as a real one and answers with the same messages, so nothing else knows the difference.
/// Nothing goes over the network.
final class DemoSwitcher: SwitcherLink {
    private struct Message {
        let name: String
        var bytes: [UInt8]
    }

    private enum Fade { case transition, toBlack }

    private let onEvent: (AtemSocket.Event) -> Void
    private var messages = startingState.map { Message(name: $0.name, bytes: $0.payload) }
    private var fade: (kind: Fade, start: Date, seconds: Double)?
    private var sendsLevels = false
    private var clock: Timer?
    private var streamStart = Date(), recordStart = Date()
    /// Where the picture in picture goes for key frames A and B.
    private var keyFrames: [Int: [UInt8]] = [:]
    private var macros = sampleMacros.map(\.commands)
    private var playing: Task<Void, Never>?

    init(onEvent: @escaping (AtemSocket.Event) -> Void) { self.onEvent = onEvent }

    func start() {
        onEvent(.established(address: nil))
        onEvent(.commands(messages.map { AtemCommand($0.name, $0.bytes) }))
    }

    func stop() {
        playing?.cancel()
        clock?.invalidate()
        clock = nil
    }

    func send(_ commands: [AtemCommand]) {
        for command in commands {
            record(command)
            perform(command)
        }
    }

    // MARK: - State

    private func bytes(_ name: String) -> [UInt8] { messages.first { $0.name == name }?.bytes ?? [] }

    private func set(_ name: String, where matches: ([UInt8]) -> Bool = { _ in true }, _ change: (inout [UInt8]) -> Void) {
        guard let index = messages.firstIndex(where: { $0.name == name && matches($0.bytes) }) else { return }
        change(&messages[index].bytes)
        onEvent(.commands([AtemCommand(name, messages[index].bytes)]))
    }

    private func set(_ name: String, _ offset: Int, to bytes: some Collection<UInt8>, where matches: ([UInt8]) -> Bool = { _ in true }) {
        set(name, where: matches) { $0.replaceSubrange(offset..<(offset + bytes.count), with: bytes) }
    }

    private func toggle(_ name: String, _ offset: Int) { set(name) { $0[offset] = $0[offset] == 0 ? 1 : 0 } }

    // MARK: - Commands

    private func perform(_ command: AtemCommand) {
        let p = command.payload
        let reader = PayloadReader(p)
        let isSameChannel = { (message: [UInt8]) in message[0..<2] == p[2..<4] && message[8..<16] == p[8..<16] }
        switch command.name {
        case "CPgI": set("PrgI", 2, to: p[2..<4])
        case "CPvI": set("PrvI", 2, to: p[2..<4])
        case "DCut": finishTransition()
        case "DAut":
            let rates = ["TMxP", "TDpP", "TWpP", "TDvP"]
            begin(.transition, frames: bytes(rates[min(Int(bytes("TrSS")[3]), 3)])[1])
        case "FtbA":
            set("FtbS") { $0[2] = 1 }
            begin(.toBlack, frames: bytes("FtbP")[1])
        case "FtbC": set("FtbP", 1, to: p[2..<3])

        case "CTTp":
            if p[0] & 1 != 0 { set("TrSS") { $0[2] = p[2]; $0[3] = p[2] } }
            if p[0] & 2 != 0 { set("TrSS", 4, to: p[3..<4]) }
        case "CTPr": set("TrPr", 1, to: p[1..<2])
        case "CTPs": reader.u16(2) >= 10000 ? finishTransition() : moveTransition(to: reader.u16(2))
        case "CTMx": set("TMxP", 1, to: p[1..<2])
        case "CTDp":
            if p[0] & 1 != 0 { set("TDpP", 1, to: p[2..<3]) }
            if p[0] & 2 != 0 { set("TDpP", 2, to: p[4..<6]) }
        case "CTWp": copy(p, reader.u16(0), to: "TWpP", [(0, 3, 1), (1, 4, 2), (8, 18, 16), (9, 19, 17)])
        case "CTDv": copy(p, reader.u16(0), to: "TDvP", [(0, 3, 1), (2, 5, 3), (10, 17, 15), (11, 18, 16)])

        case "CKOn": set("KeOn", 2, to: p[2..<3])
        case "CKeF": set("KeBP", 6, to: p[2..<4])
        case "CKeC": set("KeBP", 8, to: p[2..<4])
        case "CKTp": copy(p, Int(p[0]), to: "KeBP", [(0, 3, 2), (1, 4, 5)])
        case "CKLm": set("KeLm", 8, to: p[8..<9])
        case "CKDV":
            copy(p, reader.u32(0), to: "KeDV", [(5, 28, 24), (6, 29, 25)])
            if p[3] & 0x0f != 0 { set("KeDV", 4, to: p[8..<24]) }
        case "SFKF": keyFrames[Int(p[2])] = Array(bytes("KeDV")[4..<20])
        case "RFlK": set("KeDV", 4, to: keyFrames[Int(p[4])] ?? Self.keyGeometry(size: 1000, x: 0, y: 0))

        case "CDsL": set("DskS", 1, to: p[1..<2])
        case "DDsA": toggle("DskS", 1)
        case "CDsT": set("DskP", 1, to: p[1..<2])
        case "CDsR": set("DskP", 2, to: p[1..<2])
        case "CDsF": set("DskB", 2, to: p[2..<4])
        case "CDsC": set("DskB", 4, to: p[2..<4])
        case "CDsG": set("DskP", 8, to: p[8..<9])

        case "CAuS": set("AuxS", 2, to: p[2..<4])
        case "MPSS": set("MPCE", 2, to: p[3..<4])
        case "Capt": captureStill()
        case "CClV": set("ColV", 2, to: p[2..<8], where: { $0[0] == p[1] })
        case "CMvP": set("MvPr", 2, to: p[3..<4])
        case "VuMS": set("VuMC", 2, to: p[2..<3], where: { $0[1] == p[1] })
        case "SaMw": set("SaMw", 2, to: p[2..<3], where: { $0[1] == p[1] })
        case "CVdM": set("VidM", 0, to: p[0..<1])
        case "CCmd": onEvent(.commands([AtemCommand("CCdP", p)]))

        case "StrR":
            streamStart = Date()
            set("SRSS", 0, to: Self.u32(p[0] != 0 ? 6_000_000 : 0))
            set("SRST", 0, to: [0, 0, 0])
            set("StRS", 0, to: [0, p[0] != 0 ? 4 : 1])
        case "RcTM":
            recordStart = Date()
            set("RTMR", 0, to: [0, 0, 0])
            set("RTMS", 0, to: [0, p[0] != 0 ? 3 : 2])
        case "SRDR": set("SRST", 0, to: Self.time(since: streamStart))
        case "RMDR": set("RTMR", 0, to: Self.time(since: recordStart))
        case "CRMS": set("RMSu", 136, to: p[140..<141])

        case "CFSP":
            copy(p, reader.u16(0), to: "FASP", [(3, 26, 29), (8, 44, 49)], where: isSameChannel)
            if reader.u16(0) & 0x80 != 0 { set("FASP", 44, to: p[40..<44], where: isSameChannel) }
        case "CICP": set("AICP", 16, to: p[16..<17], where: isSameChannel)
        case "CILP": set("AILP", 16, to: p[16..<17], where: isSameChannel)
        case "CIXP": set("AIXP", 16, to: p[16..<17], where: isSameChannel)
        case "CFMP":
            copy(p, Int(p[0]), to: "FAMP", [(0, 1, 1), (4, 16, 16)])
            if p[0] & 8 != 0 { set("FAMP", 12, to: p[12..<16]) }
        case "CMCP": set("MOCP", 0, to: p[1..<2])
        case "CMLP": set("AMLP", 0, to: p[1..<2])
        case "CMPP": set("FMPP", 0, to: p[1..<2])
        case "SFLN":
            sendsLevels = p[0] != 0
            updateClock()

        case "MSRc": startRecordingMacro(reader.u16(0), name: p[6..<(6 + reader.u16(2))])
        case "MRCP": set("MRPr", 1, to: p[1..<2])
        case "MAct":
            switch p[2] {
            case 0: play(reader.u16(0))
            case 1: playing?.cancel(); set("MRPr") { $0[0] = 0; $0[2] = 0xff; $0[3] = 0xff }
            case 2: set("MRcS", 0, to: [0, 0, 0xff, 0xff])
            case 4: set("MRPr") { $0[0] &= 1 }
            default: break
            }
        default: break
        }
    }

    /// Copies single bytes whose bit is set in the mask that leads most commands.
    private func copy(_ payload: [UInt8], _ mask: Int, to name: String, _ fields: [(bit: Int, from: Int, to: Int)],
                      where matches: ([UInt8]) -> Bool = { _ in true }) {
        for field in fields where mask & 1 << field.bit != 0 {
            set(name, field.to, to: [payload[field.from]], where: matches)
        }
    }

    // MARK: - Transitions

    private func begin(_ kind: Fade, frames: UInt8) {
        fade = (kind, Date(), max(1, Double(frames)) / Double(Self.framesPerSecond))
        updateClock()
    }

    private func moveTransition(to position: Int) {
        set("TrPs") { $0[1] = position > 0 ? 1 : 0; $0[4] = UInt8(position >> 8); $0[5] = UInt8(position & 0xff) }
    }

    private func finishTransition() {
        if fade?.kind == .transition { fade = nil }
        let selection = bytes("TrSS")[4]
        if selection & 1 != 0 {
            let program = bytes("PrgI")[2..<4], preview = bytes("PrvI")[2..<4]
            set("PrgI", 2, to: preview)
            set("PrvI", 2, to: program)
        }
        if selection & 2 != 0 { toggle("KeOn", 2) }
        if bytes("DskP")[1] != 0 { toggle("DskS", 1) }
        moveTransition(to: 0)
    }

    // MARK: - Clock

    /// Runs only while something is moving.
    private func updateClock() {
        guard fade != nil || sendsLevels else {
            clock?.invalidate()
            clock = nil
            return
        }
        guard clock == nil else { return }
        let clock = Timer(timeInterval: 1 / Double(Self.framesPerSecond), repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        // Also while a menu is open.
        RunLoop.main.add(clock, forMode: .common)
        self.clock = clock
    }

    private func tick() {
        if let fade {
            let progress = Date().timeIntervalSince(fade.start) / fade.seconds
            switch fade.kind {
            case .transition: progress < 1 ? moveTransition(to: Int(progress * 10000)) : finishTransition()
            case .toBlack where progress >= 1:
                self.fade = nil
                set("FtbS") { $0[1] = $0[1] == 0 ? 1 : 0; $0[2] = 0 }
            case .toBlack: break
            }
        }
        if sendsLevels { sendLevels() }
        updateClock()
    }

    /// Two people talking: levels that rise and fall, at each channel's fader.
    private func sendLevels() {
        let now = Date().timeIntervalSinceReferenceDate
        let program = PayloadReader(bytes("PrgI")).u16(2)
        var loudest = ActionKind.silence
        var levels: [AtemCommand] = []
        for message in messages where message.name == "FASP" {
            let p = PayloadReader(message.bytes)
            let input = p.u16(0)
            let isHeard = p.u8(49) == AudioMix.on.rawValue || (p.u8(49) == AudioMix.followVideo.rawValue && input == program)
            let speech = -1600 + 700 * sin(now * 3.1 + Double(input)) + 500 * sin(now * 8.7 + Double(input * 2))
            let level = isHeard ? max(ActionKind.silence, Int(speech) + p.i32(44)) : ActionKind.silence
            loudest = max(loudest, level)
            levels.append(AtemCommand("FMLv", size: 48) {
                $0.i64(p.i64(8), at: 0)
                $0.u16(input, at: 8)
                for offset in [32, 34] { $0.u16(level, at: offset) }
            })
        }
        let master = max(ActionKind.silence, loudest + PayloadReader(bytes("FAMP")).i32(12))
        levels.append(AtemCommand("FDLv", size: 36) { for offset in [20, 22] { $0.u16(master, at: offset) } })
        onEvent(.commands(levels))
    }

    // MARK: - Stills and macros

    private func captureStill() {
        guard let slot = messages.first(where: { $0.name == "MPfe" && $0.bytes[4] == 0 })?.bytes[3] else { return }
        set("MPfe", where: { $0[3] == slot }) { $0 = Self.still(Int(slot), name: "Still \(slot + 1)").payload }
    }

    private func startRecordingMacro(_ slot: Int, name: ArraySlice<UInt8>) {
        macros += Array(repeating: [], count: max(0, slot + 1 - macros.count))
        macros[slot] = []
        set("MPrp", where: { PayloadReader($0).u16(0) == slot }) { $0 = Self.macro(slot, name: Array(name)).payload }
        set("MRcS", 0, to: [1, 0] + Self.u16(slot))
    }

    private func record(_ command: AtemCommand) {
        let status = PayloadReader(bytes("MRcS"))
        let isPause = command.name == "MAct" && command.payload[2] == 3
        // Not the requests Switch Board makes by itself, nor the buttons that control macros.
        guard status.flag(0), isPause || !["SFLN", "SRDR", "RMDR", "MAct", "MSRc", "MRCP"].contains(command.name) else { return }
        macros[status.u16(2)].append(command)
    }

    private func play(_ slot: Int) {
        guard macros.indices.contains(slot) else { return }
        playing?.cancel()
        set("MRPr") { $0[0] = 1; $0.replaceSubrange(2..<4, with: Self.u16(slot)) }
        playing = Task {
            repeat {
                for command in macros[slot] {
                    if command.name == "MAct" {
                        set("MRPr") { $0[0] |= 2 }
                        while bytes("MRPr")[0] & 2 != 0, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(50)) }
                    } else {
                        perform(command)
                    }
                    if Task.isCancelled { return }
                }
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
            } while bytes("MRPr")[1] != 0
            set("MRPr") { $0[0] = 0; $0[2] = 0xff; $0[3] = 0xff }
        }
    }
}

// MARK: - Starting state

extension DemoSwitcher {
    nonisolated static let modelName = "Demo Switcher"
    private static let framesPerSecond = 30
    private static let inputs = [1: ("Host", "HOST"), 2: ("Guest", "GST"), 3: ("Desk", "DESK"), 4: ("Slides", "SLDS")]

    private static let sampleMacros: [(name: String, commands: [AtemCommand])] = {
        func commands(_ actions: ActionKind...) -> [AtemCommand] {
            let state = SwitcherState()
            return actions.flatMap { $0.commands(for: state) }
        }
        return [
            ("Interview", commands(.keyOnAir(0, .off), .preview(1), .auto)),
            ("Slides with Host", commands(.program(4), .keyFill(0, 1), .keyCorner(0, .bottomRight), .keyOnAir(0, .on))),
            ("Wrap Up", commands(.keyOnAir(0, .off), .dskOnAir(0, .off), .fadeToBlack)),
        ]
    }()

    /// Everything a real ATEM would report on connecting, as far as Switch Board reads it.
    static let startingState: [AtemCommand] = {
        let profile = SwitcherProfile.atemMiniPro
        let corner = ActionKind.cornerPosition(.bottomRight, size: 300)
        var state = [
            AtemCommand("_ver", [0, 2, 0, 30]),
            AtemCommand("_pin", size: 44) { $0.text(modelName, at: 0) },
            AtemCommand("_top", [1, 0, 1, 1, 0, 1, 0, 0]),
            AtemCommand("_MeC", [0, 1, 0, 0]),
            AtemCommand("_mpl", [UInt8(profile.stillNames.count), 0, 0, 0]),
            AtemCommand("_MAC", [UInt8(profile.macroNames.count), 0, 0, 0]),
            AtemCommand("_DVE", [1, 0] + u16(profile.dveEffects.count) + profile.dveEffects.map { UInt8($0) }),
            AtemCommand("_VMC", u16(profile.videoModes.count) + [0, 0] + profile.videoModes.flatMap { [UInt8($0)] + Array(repeating: 0, count: 12) }),
            AtemCommand("VidM", [11, 0, 0, 0]),
        ]
        state += profile.sources.map { source in
            let name = inputs[source.id]
            return AtemCommand("InPr", size: 36) {
                $0.u16(source.id, at: 0)
                $0.text(name?.0 ?? source.name, at: 2)
                $0.text(name?.1 ?? source.shortName, at: 22)
                $0.u8(source.portType, at: 32)
                $0.u8(source.availability, at: 34)
                $0.u8(source.mixEffects, at: 35)
            }
        }
        state += [
            AtemCommand("PrgI", [0, 0, 0, 1]),
            AtemCommand("PrvI", [0, 0, 0, 2, 0, 0, 0, 0]),
            AtemCommand("TrSS", [0, 0, 0, 0, 1, 0, 0, 0]),
            AtemCommand("TrPs", size: 8) { _ in },
            AtemCommand("TrPr", size: 4) { _ in },
            AtemCommand("TMxP", [0, 30, 0, 0]),
            AtemCommand("TDpP", [0, 30] + u16(2001)),
            AtemCommand("TWpP", size: 20) { $0.u8(30, at: 1) },
            AtemCommand("TDvP", size: 20) { $0.u8(30, at: 1); $0.u8(profile.dveEffects[0], at: 3) },
            AtemCommand("FtbP", [0, 30, 0, 0]),
            AtemCommand("FtbS", size: 4) { _ in },
            AtemCommand("KeOn", size: 4) { _ in },
            AtemCommand("KeBP", size: 20) { $0.u8(KeyType.dve.rawValue, at: 2); $0.u16(1, at: 6) },
            AtemCommand("KeDV", [0, 0, 0, 0] + keyGeometry(size: 300, x: corner.x, y: corner.y) + Array(repeating: 0, count: 44)),
            AtemCommand("KeLm", size: 12) { _ in },
            AtemCommand("DskB", [0, 0] + u16(3010) + u16(3011) + [0, 0]),
            AtemCommand("DskP", size: 16) { $0.u8(30, at: 2) },
            AtemCommand("DskS", size: 8) { _ in },
            AtemCommand("AuxS", [0, 0] + u16(SourceID.multiView)),
            AtemCommand("ColV", [0, 0] + color(.blue)),
            AtemCommand("ColV", [1, 0] + color(.black)),
            AtemCommand("MPCE", [0, 1, 0, 0]),
            AtemCommand("MRPr", [0, 0, 0xff, 0xff]),
            AtemCommand("MRcS", [0, 0, 0xff, 0xff]),
            AtemCommand("StRS", [0, 1, 0, 0]),
            AtemCommand("SRSU", size: 64) { $0.text("Demo", at: 0) },
            AtemCommand("SRSS", size: 8) { _ in },
            AtemCommand("SRST", size: 8) { _ in },
            AtemCommand("RTMS", [0, 2, 0, 0] + u32(7200)),
            AtemCommand("RTMR", size: 8) { _ in },
            AtemCommand("RMSu", size: 140) { _ in },
            AtemCommand("FAMP", size: 20) { _ in },
            AtemCommand("MOCP", size: 20) { _ in },
            AtemCommand("AMLP", size: 20) { _ in },
            AtemCommand("FMPP", size: 4) { _ in },
            AtemCommand("MvPr", [0, 12, 0, 0]),
        ]
        state += profile.stillNames.indices.map { still($0, name: $0 == 0 ? "Lower Third" : $0 == 1 ? "Title Card" : "") }
        state += profile.macroNames.indices.map {
            sampleMacros.indices.contains($0) ? macro($0, name: Array(sampleMacros[$0].name.utf8)) : macro($0, name: [])
        }
        for channel in profile.audioChannels {
            state.append(AtemCommand("FASP", size: 52) {
                $0.u16(channel.id.input, at: 0)
                $0.i64(channel.id.source, at: 8)
                $0.u8(channel.supportsFollowVideo ? 7 : 3, at: 48)
                // The two people have microphones; the desk and slides are only heard while on screen.
                $0.u8((channel.id.input <= 2 ? AudioMix.on : channel.supportsFollowVideo ? .followVideo : .off).rawValue, at: 49)
            })
            state += ["AICP", "AILP", "AIXP"].map { name in
                AtemCommand(name, size: 40) { $0.u16(channel.id.input, at: 0); $0.i64(channel.id.source, at: 8) }
            }
        }
        let windows = [SourceID.preview, SourceID.program, 1, 2, 3, 4, 3010]
        for (index, source) in windows.enumerated() {
            state.append(AtemCommand("MvIn", [0, UInt8(index)] + u16(source) + [(1...5).contains(index) ? 1 : 0, index == 0 ? 1 : 0, 0, 0]))
            state.append(AtemCommand("VuMC", [0, UInt8(index), 0, 0]))
            state.append(AtemCommand("SaMw", [0, UInt8(index), 0, 0]))
        }
        for camera in profile.cameras {
            state += ActionKind.cameraIrisStep(camera, 0).commands(for: SwitcherState()).map { AtemCommand("CCdP", $0.payload) }
        }
        return state + [AtemCommand("InCm", [1, 0, 0, 0])]
    }()

    private static func still(_ slot: Int, name: String) -> AtemCommand {
        AtemCommand("MPfe", size: 24 + name.utf8.count) {
            $0.u16(slot, at: 2)
            $0.flag(!name.isEmpty, at: 4)
            $0.u8(name.utf8.count, at: 23)
            $0.text(name, at: 24)
        }
    }

    private static func macro(_ slot: Int, name: [UInt8]) -> AtemCommand {
        AtemCommand("MPrp", u16(slot) + [name.isEmpty ? 0 : 1, 0] + u16(name.count) + [0, 0] + name)
    }

    private static func keyGeometry(size: Int, x: Int, y: Int) -> [UInt8] { [size, size, x, y].flatMap(u32) }

    private static func color(_ preset: ColorPreset) -> [UInt8] {
        u16(preset.hsl.hue) + u16(preset.hsl.saturation) + u16(preset.hsl.luma)
    }

    private static func time(since start: Date) -> [UInt8] {
        let seconds = Int(Date().timeIntervalSince(start))
        return [seconds / 3600 % 100, seconds / 60 % 60, seconds % 60].map { UInt8($0) }
    }

    private nonisolated static func u16(_ value: Int) -> [UInt8] { [UInt8(truncatingIfNeeded: value >> 8), UInt8(truncatingIfNeeded: value)] }
    private nonisolated static func u32(_ value: Int) -> [UInt8] { u16(value >> 16) + u16(value) }
}
