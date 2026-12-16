import Foundation
import Observation

struct TransitionState: Equatable {
    var style = TransitionStyle.mix
    /// Bit 0 is the background, bits 1... are the upstream keys.
    var selection = 1
    var isRunning = false
    var position = 0
    var isPreviewing = false
    var mixRate = 30, dipRate = 30, wipeRate = 30, dveRate = 30
    var dipSource = 0
    var wipePattern = 0
    var wipeReversed = false, wipeFlipFlop = false
    var dveEffect = 0
    var dveReversed = false, dveFlipFlop = false

    /// The length of the transition that Auto would run, in frames. Stingers are timed by their clip.
    var rate: Int? {
        switch style {
        case .mix: mixRate
        case .dip: dipRate
        case .wipe: wipeRate
        case .dve: dveRate
        case .sting: nil
        }
    }
}

struct FadeToBlackState: Equatable {
    var isBlack = false
    var isRunning = false
    var rate = 30
}

struct KeyerState: Equatable {
    var isOnAir = false
    var type = KeyType.luma
    var isFlying = false
    var fill = 0, cut = 0
    /// Thousandths of full size; positions are thousandths of a unit on a 32 x 18 screen, centred.
    var sizeX = 1000, sizeY = 1000
    var positionX = 0, positionY = 0
    var hasBorder = false, hasShadow = false
    var isLumaInverted = false
}

struct DownstreamKeyerState: Equatable {
    var isOnAir = false
    var isRunning = false
    var isTied = false
    var rate = 30
    var fill = 0, cut = 0
    var isInverted = false
}

struct StillSlot: Equatable {
    var isUsed = false
    var name = ""
}

struct MacroSlot: Equatable {
    var isUsed = false
    var name = ""
}

struct MacroStatus: Equatable {
    var isRunning = false
    var isWaiting = false
    var isLooping = false
    var index: Int?
    var recordingIndex: Int?
}

struct StreamState: Equatable {
    enum Status { case idle, connecting, live, stopping }
    var status = Status.idle
    var hasError = false
    var service = ""
    var bitrate = 0
    var duration = ""
    var isActive: Bool { status == .live || status == .connecting }
}

struct RecordState: Equatable {
    enum Status { case idle, recording, stopping }
    var status = Status.idle
    var problem: String?
    var secondsAvailable: Int?
    var duration = ""
    var recordsInCameras = false
    var isActive: Bool { status == .recording }
}

struct AudioChannel: Equatable, Identifiable {
    var id: AudioChannelID
    var mix = AudioMix.off
    var supportedMixes: Set<AudioMix> = [.off, .on]
    /// Hundredths of a decibel.
    var faderGain = 0
    var hasEqualizer = false, hasCompressor = false, hasLimiter = false, hasExpander = false
}

struct AudioMasterState: Equatable {
    var faderGain = 0
    var hasEqualizer = false, hasCompressor = false, hasLimiter = false
    var followsFadeToBlack = false
    var crossfades = false
}

struct MultiviewWindow: Equatable {
    var source = 0
    var supportsMeter = false
    var showsMeter = false
    var supportsSafeArea = false
    var showsSafeArea = false
}

struct MultiviewState: Equatable {
    /// One bit per quadrant that is split into four small windows: 1 top left, 2 top right, 4 bottom left, 8 bottom right.
    var smallQuadrants = 12
    var isSwapped = false
    var windows: [Int: MultiviewWindow] = [:]
}

struct CameraState: Equatable {
    var focus: Double?
    var iris: Double?
    var gain: Int?
    var temperature: Int?
    var tint = 0
    var shutterMicroseconds: Int?
    var showsColorBars = false
}

/// Everything known about the connected ATEM. The ATEM sends its full state on connection and a
/// message for each change after that, whoever made it, so this follows the panel buttons and
/// other control apps too. The app never changes it directly: it sends a command and waits.
@Observable
final class SwitcherState {
    private(set) var modelName = ""
    private(set) var protocolVersion = 0
    private(set) var isReady = false

    private(set) var sources: [Int: SourceInfo] = [:]
    private(set) var program = 0
    private(set) var preview = 0
    private(set) var transition = TransitionState()
    private(set) var fadeToBlack = FadeToBlackState()
    private(set) var keyers: [KeyerState] = []
    private(set) var downstreamKeyers: [DownstreamKeyerState] = []
    private(set) var outputs: [Int] = []
    private(set) var stills: [StillSlot] = []
    private(set) var mediaPlayers: [Int] = []
    private(set) var macros: [MacroSlot] = []
    private(set) var macroStatus = MacroStatus()
    private(set) var stream = StreamState()
    private(set) var recording = RecordState()
    private(set) var supportsStreaming = false
    private(set) var supportsRecording = false
    private(set) var audioChannels: [AudioChannelID: AudioChannel] = [:]
    private(set) var audioMaster = AudioMasterState()
    private(set) var colorCount = 0
    private(set) var dveEffects: [Int] = []
    private(set) var multiview = MultiviewState()
    private(set) var videoMode = 0
    private(set) var videoModes: [Int] = []
    private(set) var cameras: [Int: CameraState] = [:]

    /// What each channel was set to before it was muted, so unmuting puts back On or Follow Video.
    @ObservationIgnored private(set) var mixBeforeMute: [AudioChannelID: AudioMix] = [:]

    var framesPerSecond: Int { VideoStandard.framesPerSecond(videoMode) }

    var orderedSources: [SourceInfo] { sources.values.sorted(by: SourceInfo.panelOrder) }
    var orderedAudioChannels: [AudioChannel] { audioChannels.values.sorted { $0.id < $1.id } }

    /// Everything that can be seen on the program output right now, including the far side of a
    /// running transition and the fills of keys that are on air.
    var liveSources: Set<Int> {
        var live: Set<Int> = [program]
        if transition.isRunning, transition.selection & 1 != 0 { live.insert(preview) }
        for key in keyers where key.isOnAir { live.insert(key.fill) }
        for key in downstreamKeyers where key.isOnAir { live.insert(key.fill) }
        return live
    }

    func source(_ id: Int) -> SourceInfo {
        sources[id] ?? SourceInfo(id: id, name: "Source \(id)", shortName: "\(id)", portType: -1, availability: 0, mixEffects: 0)
    }

    /// Takes in a batch of messages. Returns true when something the list of actions depends on
    /// changed: names, counts, which features exist.
    func apply(_ commands: [AtemCommand]) -> Bool {
        var profileChanged = false
        for command in commands {
            if apply(command) { profileChanged = true }
        }
        return profileChanged
    }

    // MARK: - Messages

    private func apply(_ command: AtemCommand) -> Bool {
        let p = PayloadReader(command.payload)
        switch command.name {
        case "_ver":
            protocolVersion = p.u32(0)
        case "_pin":
            modelName = p.string(0, length: 40)
        case "_top":
            resize(&downstreamKeyers, to: p.u8(2), with: DownstreamKeyerState())
            resize(&outputs, to: p.u8(3), with: 0)
            resize(&mediaPlayers, to: p.u8(5), with: 0)
            return true
        case "_MeC" where p.u8(0) == 0:
            resize(&keyers, to: p.u8(1), with: KeyerState())
            return true
        case "_mpl":
            resize(&stills, to: p.u8(0), with: StillSlot())
            return true
        case "_MAC":
            resize(&macros, to: p.u8(0), with: MacroSlot())
            return true
        case "_DVE":
            let count = p.u16(2)
            dveEffects = (0..<count).map { p.u8(4 + $0) }.filter { DVEEffect.names[$0] != nil }
            return true
        case "_VMC":
            // Thirteen-byte records after a four-byte count, led by the mode number.
            let count = p.u16(0)
            guard 4 + count * 13 <= p.count else { break }
            videoModes = (0..<count).map { p.u8(4 + $0 * 13) }
            return true
        case "VidM":
            videoMode = p.u8(0)
            return true
        case "InPr":
            let info = SourceInfo(id: p.u16(0), name: p.string(2, length: 20), shortName: p.string(22, length: 4),
                                  portType: p.u8(32), availability: p.u8(34), mixEffects: p.u8(35))
            guard sources[info.id] != info else { break }
            sources[info.id] = info
            return true

        case "PrgI" where p.u8(0) == 0: program = p.u16(2)
        case "PrvI" where p.u8(0) == 0: preview = p.u16(2)
        case "TrSS" where p.u8(0) == 0:
            transition.style = TransitionStyle(rawValue: p.u8(3)) ?? .mix
            transition.selection = p.u8(4)
        case "TrPs" where p.u8(0) == 0:
            transition.isRunning = p.flag(1)
            transition.position = p.u16(4)
        case "TrPr" where p.u8(0) == 0: transition.isPreviewing = p.flag(1)
        case "TMxP" where p.u8(0) == 0: transition.mixRate = p.u8(1)
        case "TDpP" where p.u8(0) == 0:
            transition.dipRate = p.u8(1)
            transition.dipSource = p.u16(2)
        case "TWpP" where p.u8(0) == 0:
            transition.wipeRate = p.u8(1)
            transition.wipePattern = p.u8(2)
            transition.wipeReversed = p.flag(16)
            transition.wipeFlipFlop = p.flag(17)
        case "TDvP" where p.u8(0) == 0:
            transition.dveRate = p.u8(1)
            transition.dveEffect = p.u8(3)
            transition.dveReversed = p.flag(15)
            transition.dveFlipFlop = p.flag(16)
        case "FtbP" where p.u8(0) == 0: fadeToBlack.rate = p.u8(1)
        case "FtbS" where p.u8(0) == 0:
            fadeToBlack.isBlack = p.flag(1)
            fadeToBlack.isRunning = p.flag(2)

        case "KeOn" where p.u8(0) == 0: updateKeyer(p.u8(1)) { $0.isOnAir = p.flag(2) }
        case "KeBP" where p.u8(0) == 0:
            updateKeyer(p.u8(1)) {
                $0.type = KeyType(rawValue: p.u8(2)) ?? .luma
                $0.isFlying = p.flag(5)
                $0.fill = p.u16(6)
                $0.cut = p.u16(8)
            }
        case "KeDV" where p.u8(0) == 0:
            updateKeyer(p.u8(1)) {
                $0.sizeX = p.u32(4)
                $0.sizeY = p.u32(8)
                $0.positionX = p.i32(12)
                $0.positionY = p.i32(16)
                $0.hasBorder = p.flag(24)
                $0.hasShadow = p.flag(25)
            }
        case "KeLm" where p.u8(0) == 0: updateKeyer(p.u8(1)) { $0.isLumaInverted = p.flag(8) }

        case "DskB":
            updateDownstreamKeyer(p.u8(0)) {
                $0.fill = p.u16(2)
                $0.cut = p.u16(4)
            }
        case "DskP":
            updateDownstreamKeyer(p.u8(0)) {
                $0.isTied = p.flag(1)
                $0.rate = p.u8(2)
                $0.isInverted = p.flag(8)
            }
        case "DskS":
            updateDownstreamKeyer(p.u8(0)) {
                $0.isOnAir = p.flag(1)
                $0.isRunning = p.flag(2)
            }
        case "AuxS" where outputs.indices.contains(p.u8(0)): outputs[p.u8(0)] = p.u16(2)

        case "ColV":
            guard p.u8(0) >= colorCount else { break }
            colorCount = p.u8(0) + 1
            return true
        case "MPfe" where p.u8(0) == 0 && stills.indices.contains(p.u16(2)):
            let used = p.flag(4)
            // The name of an empty slot is leftover memory.
            let slot = StillSlot(isUsed: used, name: used ? p.string(24, length: p.u8(23)) : "")
            guard stills[p.u16(2)] != slot else { break }
            stills[p.u16(2)] = slot
            return true
        case "MPCE" where mediaPlayers.indices.contains(p.u8(0)): mediaPlayers[p.u8(0)] = p.u8(2)
        case "MPrp" where macros.indices.contains(p.u16(0)):
            let slot = MacroSlot(isUsed: p.flag(2), name: p.string(8, length: p.u16(4)))
            guard macros[p.u16(0)] != slot else { break }
            macros[p.u16(0)] = slot
            return true
        case "MRPr":
            macroStatus.isRunning = p.u8(0) & 1 != 0
            macroStatus.isWaiting = p.u8(0) & 2 != 0
            macroStatus.isLooping = p.flag(1)
            macroStatus.index = p.u16(2) == 0xffff ? nil : p.u16(2)
        case "MRcS": macroStatus.recordingIndex = p.flag(0) ? p.u16(2) : nil

        case "StRS":
            let raw = p.u16(0)
            stream.status = raw & 0x20 != 0 ? .stopping : raw & 0x04 != 0 ? .live : raw & 0x02 != 0 ? .connecting : .idle
            stream.hasError = raw & 0x8010 != 0
            return enable(&supportsStreaming)
        case "SRSU": stream.service = p.string(0, length: 64)
        case "SRSS": stream.bitrate = p.u32(0)
        case "SRST": stream.duration = Self.duration(p)
        case "RTMS":
            let raw = p.u16(0)
            recording.status = raw & 0x80 != 0 ? .stopping : raw & 0x01 != 0 ? .recording : .idle
            recording.problem = Self.recordingProblem(raw)
            recording.secondsAvailable = p.u32(4) == 0xffff_ffff ? nil : p.u32(4)
            return enable(&supportsRecording)
        case "RTMR": recording.duration = Self.duration(p)
        case "RMSu": recording.recordsInCameras = p.flag(136)

        case "FASP":
            let id = AudioChannelID(input: p.u16(0), source: p.i64(8))
            let isNew = audioChannels[id] == nil
            updateChannel(id) {
                $0.hasEqualizer = p.flag(29)
                $0.faderGain = p.i32(44)
                $0.supportedMixes = Set(AudioMix.allCases.filter { p.u8(48) & $0.rawValue != 0 })
                $0.mix = AudioMix(rawValue: p.u8(49)) ?? .off
            }
            if let mix = audioChannels[id]?.mix, mix != .off { mixBeforeMute[id] = mix }
            return isNew
        case "FASD":
            return audioChannels.removeValue(forKey: AudioChannelID(input: p.u16(0), source: p.i64(8))) != nil
        case "AICP": updateExistingChannel(p) { $0.hasCompressor = p.flag(16) }
        case "AILP": updateExistingChannel(p) { $0.hasLimiter = p.flag(16) }
        case "AIXP": updateExistingChannel(p) { $0.hasExpander = p.flag(16) }
        case "FAMP":
            audioMaster.hasEqualizer = p.flag(1)
            audioMaster.faderGain = p.i32(12)
            audioMaster.followsFadeToBlack = p.flag(16)
        case "MOCP": audioMaster.hasCompressor = p.flag(0)
        case "AMLP": audioMaster.hasLimiter = p.flag(0)
        case "FMPP": audioMaster.crossfades = p.flag(0)

        case "MvPr" where p.u8(0) == 0:
            multiview.smallQuadrants = p.u8(1)
            multiview.isSwapped = p.flag(2)
        case "MvIn" where p.u8(0) == 0:
            let isNew = multiview.windows[p.u8(1)] == nil
            multiview.windows[p.u8(1), default: MultiviewWindow()].source = p.u16(2)
            multiview.windows[p.u8(1)]?.supportsMeter = p.flag(4)
            multiview.windows[p.u8(1)]?.supportsSafeArea = p.flag(5)
            return isNew
        case "VuMC" where p.u8(0) == 0: multiview.windows[p.u8(1), default: MultiviewWindow()].showsMeter = p.flag(2)
        case "SaMw" where p.u8(0) == 0: multiview.windows[p.u8(1), default: MultiviewWindow()].showsSafeArea = p.flag(2)

        case "CCdP":
            let isNew = cameras[p.u8(0)] == nil
            updateCamera(p)
            return isNew
        case "InCm":
            isReady = true
            return true
        default:
            break
        }
        return false
    }

    private func updateCamera(_ p: PayloadReader) {
        var camera = cameras[p.u8(0)] ?? CameraState()
        let data = 16
        switch (p.u8(1), p.u8(2)) {
        case (0, 0): camera.focus = Double(p.i16(data)) / 2048
        case (0, 3): camera.iris = Double(p.i16(data)) / 2048
        case (1, 13): camera.gain = p.i8(data)
        case (1, 2):
            camera.temperature = p.i16(data)
            camera.tint = p.i16(data + 2)
        case (1, 5): camera.shutterMicroseconds = p.i32(data)
        case (4, 4): camera.showsColorBars = p.u8(data) != 0
        default: break
        }
        cameras[p.u8(0)] = camera
    }

    // MARK: - Helpers

    private func resize<T>(_ array: inout [T], to count: Int, with element: T) {
        array = Array(repeating: element, count: count)
    }

    private func enable(_ feature: inout Bool) -> Bool {
        guard !feature else { return false }
        feature = true
        return true
    }

    private func updateKeyer(_ index: Int, _ change: (inout KeyerState) -> Void) {
        guard keyers.indices.contains(index) else { return }
        change(&keyers[index])
    }

    private func updateDownstreamKeyer(_ index: Int, _ change: (inout DownstreamKeyerState) -> Void) {
        guard downstreamKeyers.indices.contains(index) else { return }
        change(&downstreamKeyers[index])
    }

    private func updateChannel(_ id: AudioChannelID, _ change: (inout AudioChannel) -> Void) {
        var channel = audioChannels[id] ?? AudioChannel(id: id)
        change(&channel)
        audioChannels[id] = channel
    }

    private func updateExistingChannel(_ p: PayloadReader, _ change: (inout AudioChannel) -> Void) {
        let id = AudioChannelID(input: p.u16(0), source: p.i64(8))
        guard audioChannels[id] != nil else { return }
        updateChannel(id, change)
    }

    private static func duration(_ p: PayloadReader) -> String {
        String(format: "%02d:%02d:%02d", p.u8(0), p.u8(1), p.u8(2))
    }

    private static func recordingProblem(_ raw: Int) -> String? {
        if raw & 0x04 != 0 { return "Disk full" }
        if raw & 0x08 != 0 { return "Disk error" }
        if raw & 0x10 != 0 { return "Disk not formatted" }
        if raw & 0x20 != 0 { return "Dropping frames" }
        if raw & 0x02 == 0 { return "No disk" }
        return nil
    }
}

extension SourceInfo {
    /// Inputs first, then media players, then colours, bars and black.
    nonisolated static func panelOrder(_ a: SourceInfo, _ b: SourceInfo) -> Bool {
        func rank(_ source: SourceInfo) -> Int {
            switch source.portType {
            case 0: 0
            case 6: 1
            case 4: 2
            case 5: 3
            case 3: 4
            case 2: 5
            case 1: 6
            default: 7
            }
        }
        return (rank(a), a.id) < (rank(b), b.id)
    }
}
