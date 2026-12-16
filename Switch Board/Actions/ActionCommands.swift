import Foundation

extension ActionKind {
    /// The messages that carry out this action, given what the ATEM is doing now.
    /// Empty when there is nothing to do, including for actions that belong to the app.
    func commands(for state: SwitcherState) -> [AtemCommand] {
        switch self {
        case .program(let source): [Self.source("CPgI", source)]
        case .preview(let source): [Self.source("CPvI", source)]
        case .autoTo(let source):
            // Already live: an Auto would swap it away again.
            source == state.program ? [] : [Self.source("CPvI", source), AtemCommand("DAut", size: 4) { _ in }]
        case .cut: [AtemCommand("DCut", size: 4) { _ in }]
        case .auto: [AtemCommand("DAut", size: 4) { _ in }]
        case .fadeToBlack: [AtemCommand("FtbA", size: 4) { _ in }]
        case .fadeToBlackRateStep(let step): [Self.fadeToBlackRate(Self.rate(state.fadeToBlack.rate + step))]

        case .transitionStyle(let style):
            [AtemCommand("CTTp", size: 4) { $0.u8(1, at: 0); $0.u8(style.rawValue, at: 2) }]
        case .transitionRate(let tenths):
            Self.transitionRate(state.framesPerSecond * tenths / 10, for: state.transition.style)
        case .transitionRateStep(let step):
            Self.transitionRate((state.transition.rate ?? 0) + step, for: state.transition.style)
        case .previewTransition:
            [AtemCommand("CTPr", size: 4) { $0.flag(!state.transition.isPreviewing, at: 1) }]
        case .nextBackground: Self.nextTransition(toggling: 1, in: state.transition.selection)
        case .nextKey(let key): Self.nextTransition(toggling: 2 << key, in: state.transition.selection)
        case .dipSource(let source): [AtemCommand("CTDp", size: 8) { $0.u8(2, at: 0); $0.u16(source, at: 4) }]
        case .wipePattern(let pattern): [Self.wipe(1 << 1) { $0.u8(pattern, at: 4) }]
        case .wipeReverse: [Self.wipe(1 << 8) { $0.flag(!state.transition.wipeReversed, at: 18) }]
        case .wipeFlipFlop: [Self.wipe(1 << 9) { $0.flag(!state.transition.wipeFlipFlop, at: 19) }]
        case .dveEffect(let effect): [Self.dve(1 << 2) { $0.u8(effect, at: 5) }]
        case .dveReverse: [Self.dve(1 << 10) { $0.flag(!state.transition.dveReversed, at: 17) }]
        case .dveFlipFlop: [Self.dve(1 << 11) { $0.flag(!state.transition.dveFlipFlop, at: 18) }]

        case .keyOnAir(let key, let change):
            [AtemCommand("CKOn", size: 4) { $0.u8(key, at: 1); $0.flag(change.applied(to: state.keyer(key).isOnAir), at: 2) }]
        case .keyType(let key, let type): [Self.keyType(key, type)]
        case .keyFill(let key, let source): [AtemCommand("CKeF", size: 4) { $0.u8(key, at: 1); $0.u16(source, at: 2) }]
        case .keyCut(let key, let source): [AtemCommand("CKeC", size: 4) { $0.u8(key, at: 1); $0.u16(source, at: 2) }]
        case .keyCorner(let key, let corner): Self.moveKey(key, to: corner, in: state)
        case .keySizeStep(let key, let step): Self.resizeKey(key, by: step, in: state)
        case .keyBorder(let key): [Self.keyDVE(key, 1 << 5) { $0.flag(!state.keyer(key).hasBorder, at: 28) }]
        case .keyShadow(let key): [Self.keyDVE(key, 1 << 6) { $0.flag(!state.keyer(key).hasShadow, at: 29) }]
        case .keyInvert(let key):
            [AtemCommand("CKLm", size: 12) { $0.u8(1 << 3, at: 0); $0.u8(key, at: 2); $0.flag(!state.keyer(key).isLumaInverted, at: 8) }]
        case .keyFly(let key):
            [AtemCommand("CKTp", size: 8) { $0.u8(2, at: 0); $0.u8(key, at: 2); $0.flag(!state.keyer(key).isFlying, at: 4) }]
        case .keyRunTo(let key, let frame): [AtemCommand("RFlK", size: 8) { $0.u8(key, at: 2); $0.u8(frame.rawValue, at: 4) }]
        case .keyStore(let key, let frame): [AtemCommand("SFKF", size: 4) { $0.u8(key, at: 1); $0.u8(frame.rawValue, at: 2) }]

        case .dskOnAir(let key, let change):
            [AtemCommand("CDsL", size: 4) { $0.u8(key, at: 0); $0.flag(change.applied(to: state.downstreamKeyer(key).isOnAir), at: 1) }]
        case .dskAuto(let key):
            // The keyer number moved along one byte in firmware 8.0.1.
            [AtemCommand("DDsA", size: 4) { $0.u8(key, at: state.protocolVersion >= 0x0002_001d ? 1 : 0) }]
        case .dskTie(let key): [AtemCommand("CDsT", size: 4) { $0.u8(key, at: 0); $0.flag(!state.downstreamKeyer(key).isTied, at: 1) }]
        case .dskFill(let key, let source): [AtemCommand("CDsF", size: 4) { $0.u8(key, at: 0); $0.u16(source, at: 2) }]
        case .dskCut(let key, let source): [AtemCommand("CDsC", size: 4) { $0.u8(key, at: 0); $0.u16(source, at: 2) }]
        case .dskInvert(let key):
            [AtemCommand("CDsG", size: 12) { $0.u8(1 << 3, at: 0); $0.u8(key, at: 1); $0.flag(!state.downstreamKeyer(key).isInverted, at: 8) }]
        case .dskRateStep(let key, let step):
            [AtemCommand("CDsR", size: 4) { $0.u8(key, at: 0); $0.u8(Self.rate(state.downstreamKeyer(key).rate + step), at: 1) }]

        case .output(let output, let source): [AtemCommand("CAuS", size: 4) { $0.u8(1, at: 0); $0.u8(output, at: 1); $0.u16(source, at: 2) }]
        case .still(let player, let still): [Self.still(still, on: player)]
        case .stillStep(let player, let step): Self.stepStill(on: player, by: step, in: state)
        case .captureStill: [AtemCommand("Capt")]
        case .color(let generator, let preset):
            [AtemCommand("CClV", size: 8) {
                $0.u8(7, at: 0)
                $0.u8(generator, at: 1)
                $0.u16(preset.hsl.hue, at: 2)
                $0.u16(preset.hsl.saturation, at: 4)
                $0.u16(preset.hsl.luma, at: 6)
            }]

        case .macroRun(let macro): [Self.macro(0, index: macro)]
        case .macroStop: [Self.macro(1)]
        case .macroContinue: [Self.macro(4)]
        case .macroRecord: Self.recordMacro(in: state)
        case .macroStopRecording: [Self.macro(2)]
        case .macroUserWait: [Self.macro(3)]
        case .macroLoop: [AtemCommand("MRCP", size: 4) { $0.u8(1, at: 0); $0.flag(!state.macroStatus.isLooping, at: 1) }]

        case .stream(let change): [AtemCommand("StrR", size: 4) { $0.flag(change.applied(to: state.stream.isActive), at: 0) }]
        case .record(let change): [AtemCommand("RcTM", size: 4) { $0.flag(change.applied(to: state.recording.isActive), at: 0) }]
        case .recordSwitchDisk: [AtemCommand("RMSp")]
        case .recordInCameras:
            [AtemCommand("CRMS", size: 144) { $0.u8(1 << 3, at: 0); $0.flag(!state.recording.recordsInCameras, at: 140) }]

        case .audioMix(let channel, let mix): [Self.audioMix(channel, mix)]
        case .audioMute(let channel): [Self.audioMix(channel, state.mixAfterMuteToggle(channel))]
        case .audioGainStep(let channel, let step):
            [Self.audioGain(channel, Self.gain(state.channel(channel).faderGain, steppedBy: step))]
        case .audioEqualizer(let channel):
            [Self.audio("CFSP", size: 48, channel) { $0.u16(1 << 3, at: 0); $0.flag(!state.channel(channel).hasEqualizer, at: 26) }]
        case .audioCompressor(let channel):
            [Self.audio("CICP", size: 40, channel) { $0.u8(1, at: 0); $0.flag(!state.channel(channel).hasCompressor, at: 16) }]
        case .audioLimiter(let channel):
            [Self.audio("CILP", size: 36, channel) { $0.u8(1, at: 0); $0.flag(!state.channel(channel).hasLimiter, at: 16) }]
        case .audioExpander(let channel):
            [Self.audio("CIXP", size: 40, channel) { $0.u8(1, at: 0); $0.flag(!state.channel(channel).hasExpander, at: 16) }]
        case .masterGainStep(let step): [Self.masterGain(Self.gain(state.audioMaster.faderGain, steppedBy: step))]
        case .masterEqualizer:
            [AtemCommand("CFMP", size: 20) { $0.u8(1, at: 0); $0.flag(!state.audioMaster.hasEqualizer, at: 1) }]
        case .masterCompressor:
            [AtemCommand("CMCP", size: 24) { $0.u8(1, at: 0); $0.flag(!state.audioMaster.hasCompressor, at: 1) }]
        case .masterLimiter:
            [AtemCommand("CMLP", size: 20) { $0.u8(1, at: 0); $0.flag(!state.audioMaster.hasLimiter, at: 1) }]
        case .masterFollowFade:
            [AtemCommand("CFMP", size: 20) { $0.u8(1 << 4, at: 0); $0.flag(!state.audioMaster.followsFadeToBlack, at: 16) }]
        case .audioCrossfade:
            [AtemCommand("CMPP", size: 4) { $0.u8(1, at: 0); $0.flag(!state.audioMaster.crossfades, at: 1) }]
        case .resetPeaks: [AtemCommand("RFLP", [3, 1, 0, 4])]

        case .cameraAutoFocus(let camera): [Self.camera(camera, 0, 1, .trigger)]
        case .cameraAutoIris(let camera): [Self.camera(camera, 0, 5, .trigger)]
        case .cameraAutoWhiteBalance(let camera): [Self.camera(camera, 1, 3, .trigger)]
        case .cameraFocusStep(let camera, let step):
            [Self.camera(camera, 0, 0, .fixed([Self.fraction(state.camera(camera).focus ?? 0.5, steppedBy: step, of: 50)]))]
        case .cameraIrisStep(let camera, let step):
            [Self.camera(camera, 0, 3, .fixed([Self.fraction(state.camera(camera).iris ?? 0.5, steppedBy: step, of: 20)]))]
        case .cameraGainStep(let camera, let step):
            [Self.camera(camera, 1, 13, .int8([Self.next(in: Self.cameraGains, from: state.camera(camera).gain ?? 0, by: step)]))]
        case .cameraTemperatureStep(let camera, let step):
            [Self.camera(camera, 1, 2, .int16([min(10000, max(2500, (state.camera(camera).temperature ?? 5600) + step * 100)), state.camera(camera).tint]))]
        case .cameraShutterStep(let camera, let step):
            // The list runs from slow to fast, so "faster" moves up it.
            [Self.camera(camera, 1, 5, .int32([Self.next(in: Self.cameraShutters, from: state.camera(camera).shutterMicroseconds ?? 20000, by: step)]))]
        case .cameraColorBars(let camera):
            // The value is how many seconds the bars stay up; the camera clamps it to 30.
            [Self.camera(camera, 4, 4, .int8([state.camera(camera).showsColorBars ? 0 : 30]))]
        case .cameraRecord(let camera, let on): [Self.camera(camera, 10, 1, .int8([on ? 2 : 0, 0, 0, 0, 0]))]

        case .multiviewSwap:
            [AtemCommand("CMvP", size: 4) { $0.u8(2, at: 0); $0.flag(!state.multiview.isSwapped, at: 3) }]
        case .multiviewMeter(let window):
            [AtemCommand("VuMS", size: 4) { $0.u8(window, at: 1); $0.flag(!(state.multiview.windows[window]?.showsMeter ?? false), at: 2) }]
        case .multiviewSafeArea:
            state.multiview.windows.filter(\.value.supportsSafeArea).keys.sorted().map { window in
                AtemCommand("SaMw", size: 4) { $0.u8(window, at: 1); $0.flag(!(state.multiview.windows[window]?.showsSafeArea ?? false), at: 2) }
            }
        case .videoMode(let mode): mode == state.videoMode ? [] : [AtemCommand("CVdM", size: 4) { $0.u8(mode, at: 0) }]
        case .saveStartupState: [AtemCommand("SRsv", size: 4) { _ in }]
        case .clearStartupState: [AtemCommand("SRcl", size: 4) { _ in }]
        case .app: []
        }
    }

    // MARK: - Messages with a value, also used by sliders and menus

    static func transitionPosition(_ position: Int) -> AtemCommand {
        AtemCommand("CTPs", size: 4) { $0.u16(min(10000, max(0, position)), at: 2) }
    }

    static func audioGain(_ channel: AudioChannelID, _ gain: Int) -> AtemCommand {
        audio("CFSP", size: 48, channel) { $0.u16(1 << 7, at: 0); $0.i32(gain, at: 40) }
    }

    static func masterGain(_ gain: Int) -> AtemCommand {
        AtemCommand("CFMP", size: 20) { $0.u8(1 << 3, at: 0); $0.i32(gain, at: 12) }
    }

    static func sendAudioLevels(_ on: Bool) -> AtemCommand { AtemCommand("SFLN", size: 4) { $0.flag(on, at: 0) } }
    static let requestStreamDuration = AtemCommand("SRDR")
    static let requestRecordDuration = AtemCommand("RMDR")

    // MARK: - Building blocks

    private static func source(_ name: String, _ source: Int) -> AtemCommand {
        AtemCommand(name, size: 4) { $0.u16(source, at: 2) }
    }

    private static func rate(_ frames: Int) -> Int { min(250, max(1, frames)) }

    private static func fadeToBlackRate(_ frames: Int) -> AtemCommand {
        AtemCommand("FtbC", size: 4) { $0.u8(1, at: 0); $0.u8(frames, at: 2) }
    }

    private static func transitionRate(_ frames: Int, for style: TransitionStyle) -> [AtemCommand] {
        let frames = rate(frames)
        switch style {
        case .mix: return [AtemCommand("CTMx", size: 4) { $0.u8(frames, at: 1) }]
        case .dip: return [AtemCommand("CTDp", size: 8) { $0.u8(1, at: 0); $0.u8(frames, at: 2) }]
        case .wipe: return [wipe(1) { $0.u8(frames, at: 3) }]
        case .dve: return [dve(1) { $0.u8(frames, at: 3) }]
        case .sting: return []
        }
    }

    private static func wipe(_ mask: Int, _ fill: (inout PayloadWriter) -> Void) -> AtemCommand {
        AtemCommand("CTWp", size: 20) { $0.u16(mask, at: 0); fill(&$0) }
    }

    private static func dve(_ mask: Int, _ fill: (inout PayloadWriter) -> Void) -> AtemCommand {
        AtemCommand("CTDv", size: 20) { $0.u16(mask, at: 0); fill(&$0) }
    }

    /// The next transition must include something, so turning off the last part does nothing.
    private static func nextTransition(toggling bit: Int, in selection: Int) -> [AtemCommand] {
        let changed = selection ^ bit
        guard changed != 0 else { return [] }
        return [AtemCommand("CTTp", size: 4) { $0.u8(2, at: 0); $0.u8(changed, at: 3) }]
    }

    private static func keyType(_ key: Int, _ type: KeyType) -> AtemCommand {
        AtemCommand("CKTp", size: 8) { $0.u8(1, at: 0); $0.u8(key, at: 2); $0.u8(type.rawValue, at: 3) }
    }

    private static func keyDVE(_ key: Int, _ mask: Int, _ fill: (inout PayloadWriter) -> Void) -> AtemCommand {
        AtemCommand("CKDV", size: 64) { $0.i32(mask, at: 0); $0.u8(key, at: 5); fill(&$0) }
    }

    static func keyGeometry(_ key: Int, size: Int, x: Int, y: Int) -> AtemCommand {
        keyDVE(key, 0b1111) {
            $0.i32(size, at: 8)
            $0.i32(size, at: 12)
            $0.i32(x, at: 16)
            $0.i32(y, at: 20)
        }
    }

    /// Tucks the picture into a corner at its current size. The screen is 32 units wide and 18
    /// high with zero in the middle, so a picture at 25% reaches 4 units either side of its centre.
    static func cornerPosition(_ corner: ScreenCorner, size: Int) -> (x: Int, y: Int) {
        let margin = 600
        let x = 16000 - 16 * size - margin
        let y = 9000 - 9 * size - margin
        switch corner {
        case .topLeft: return (-x, y)
        case .topRight: return (x, y)
        case .bottomLeft: return (-x, -y)
        case .bottomRight: return (x, -y)
        }
    }

    private static func moveKey(_ key: Int, to corner: ScreenCorner, in state: SwitcherState) -> [AtemCommand] {
        let keyer = state.keyer(key)
        // A full-size picture has no corner to go to, so shrink it first.
        let size = (50...900).contains(keyer.sizeX) ? keyer.sizeX : 300
        let position = cornerPosition(corner, size: size)
        let move = keyGeometry(key, size: size, x: position.x, y: position.y)
        return keyer.type == .dve || keyer.isFlying ? [move] : [keyType(key, .dve), move]
    }

    /// Grows or shrinks in steps of 5%, keeping a picture that sits in a corner in that corner.
    private static func resizeKey(_ key: Int, by step: Int, in state: SwitcherState) -> [AtemCommand] {
        let keyer = state.keyer(key)
        let size = min(1000, max(50, keyer.sizeX + step * 50))
        let corner = ScreenCorner.allCases.first {
            let position = cornerPosition($0, size: keyer.sizeX)
            return abs(position.x - keyer.positionX) < 50 && abs(position.y - keyer.positionY) < 50
        }
        if let corner, size <= 900 {
            let position = cornerPosition(corner, size: size)
            return [keyGeometry(key, size: size, x: position.x, y: position.y)]
        }
        return [keyGeometry(key, size: size, x: keyer.positionX, y: keyer.positionY)]
    }

    private static func still(_ still: Int, on player: Int) -> AtemCommand {
        AtemCommand("MPSS", size: 8) { $0.u8(3, at: 0); $0.u8(player, at: 1); $0.u8(1, at: 2); $0.u8(still, at: 3) }
    }

    /// Steps through the slots that have a picture in them, wrapping round.
    private static func stepStill(on player: Int, by step: Int, in state: SwitcherState) -> [AtemCommand] {
        guard state.mediaPlayers.indices.contains(player) else { return [] }
        let used = state.stills.indices.filter { state.stills[$0].isUsed }
        guard !used.isEmpty else { return [] }
        let current = state.mediaPlayers[player]
        let next = step > 0 ? used.first { $0 > current } ?? used[0] : used.last { $0 < current } ?? used[used.count - 1]
        return [still(next, on: player)]
    }

    private static func macro(_ operation: Int, index: Int = 0xffff) -> AtemCommand {
        AtemCommand("MAct", size: 4) { $0.u16(index, at: 0); $0.u8(operation, at: 2) }
    }

    /// Records into the first empty slot, named after its number. Never replaces a macro.
    private static func recordMacro(in state: SwitcherState) -> [AtemCommand] {
        guard state.macroStatus.recordingIndex == nil, let slot = state.macros.firstIndex(where: { !$0.isUsed }) else { return [] }
        return [startRecording(macro: slot, named: "Macro \(slot + 1)")]
    }

    static func startRecording(macro: Int, named name: String) -> AtemCommand {
        let name = Array(name.utf8)
        var writer = PayloadWriter(size: (8 + name.count + 3) / 4 * 4)
        writer.u16(macro, at: 0)
        writer.u16(name.count, at: 2)
        for (index, byte) in name.enumerated() { writer.u8(Int(byte), at: 6 + index) }
        return AtemCommand("MSRc", writer.bytes)
    }

    private static func audio(_ name: String, size: Int, _ channel: AudioChannelID, _ fill: (inout PayloadWriter) -> Void) -> AtemCommand {
        AtemCommand(name, size: size) { $0.u16(channel.input, at: 2); $0.i64(channel.source, at: 8); fill(&$0) }
    }

    private static func audioMix(_ channel: AudioChannelID, _ mix: AudioMix) -> AtemCommand {
        audio("CFSP", size: 48, channel) { $0.u16(1 << 8, at: 0); $0.u8(mix.rawValue, at: 44) }
    }

    /// Faders run from -60 dB to +10 dB, then straight to silence at the bottom.
    static let silence = -10000
    static func gain(_ current: Int, steppedBy decibels: Int) -> Int {
        if current <= -6000 { return decibels > 0 ? -5900 : silence }
        let next = min(1000, current + decibels * 100)
        return next <= -6000 ? silence : next
    }

    // MARK: - Camera control

    private enum CameraValue {
        case trigger, int8([Int]), int16([Int]), int32([Int]), fixed([Double])
    }

    private static let cameraGains = [-12, -6, 0, 6, 12, 18, 24, 30, 36]
    private static let cameraShutters = [24, 25, 30, 50, 60, 100, 125, 200, 250, 500, 1000, 2000].map { 1_000_000 / $0 }

    private static func next(in list: [Int], from current: Int, by step: Int) -> Int {
        let nearest = list.indices.min { abs(list[$0] - current) < abs(list[$1] - current) } ?? 0
        return list[min(list.count - 1, max(0, nearest + step))]
    }

    private static func fraction(_ current: Double, steppedBy step: Int, of steps: Double) -> Double {
        min(1, max(0, current + Double(step) / steps))
    }

    private static func camera(_ camera: Int, _ category: Int, _ parameter: Int, _ value: CameraValue) -> AtemCommand {
        // Type, how many values, how wide each is, and where in the header the count goes.
        let (type, values, width, countOffset): (Int, [Int], Int, Int) = switch value {
        case .trigger: (0, [], 1, 6)
        case .int8(let values): (1, values, 1, 6)
        case .int16(let values): (2, values, 2, 8)
        case .int32(let values): (3, values, 4, 10)
        case .fixed(let values): (128, values.map { Int(($0 * 2048).rounded()) }, 2, 8)
        }
        let dataSize = (values.count * width + 7) / 8 * 8
        return AtemCommand("CCmd", size: 16 + dataSize) {
            $0.u8(camera, at: 0)
            $0.u8(category, at: 1)
            $0.u8(parameter, at: 2)
            $0.u8(type, at: 4)
            $0.u16(values.count, at: countOffset)
            for (index, value) in values.enumerated() {
                let offset = 16 + index * width
                switch width {
                case 1: $0.u8(value, at: offset)
                case 2: $0.u16(value, at: offset)
                default: $0.i32(value, at: offset)
                }
            }
        }
    }
}

extension SwitcherState {
    func keyer(_ index: Int) -> KeyerState { keyers.indices.contains(index) ? keyers[index] : KeyerState() }
    func downstreamKeyer(_ index: Int) -> DownstreamKeyerState {
        downstreamKeyers.indices.contains(index) ? downstreamKeyers[index] : DownstreamKeyerState()
    }
    func channel(_ id: AudioChannelID) -> AudioChannel { audioChannels[id] ?? AudioChannel(id: id) }
    func camera(_ id: Int) -> CameraState { cameras[id] ?? CameraState() }

    func mixAfterMuteToggle(_ id: AudioChannelID) -> AudioMix {
        channel(id).mix == .off ? mixBeforeMute[id] ?? .on : .off
    }
}
