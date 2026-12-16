import Foundation
import Testing
@testable import Switch_Board

/// Compares the messages the app sends, byte for byte, with ones made by atem-connection, the
/// open-source library behind Bitfocus Companion's ATEM support (Fixtures/packets.json).
struct CommandTests {
    private struct Packet: Decodable { let name: String; let hex: String }

    private static let packets: [String: Packet] = {
        let url = Bundle(for: Token.self).url(forResource: "packets", withExtension: "json")!
        return try! JSONDecoder().decode([String: Packet].self, from: Data(contentsOf: url))
    }()

    private func expect(_ commands: [AtemCommand], match key: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
        let packet = try #require(Self.packets[key], "no reference packet \(key)", sourceLocation: sourceLocation)
        let command = try #require(commands.first, "\(key): nothing sent", sourceLocation: sourceLocation)
        #expect(commands.count == 1, sourceLocation: sourceLocation)
        #expect(command.name == packet.name, "\(key)", sourceLocation: sourceLocation)
        #expect(command.payload.map { String(format: "%02x", $0) }.joined() == packet.hex, "\(key)", sourceLocation: sourceLocation)
    }

    @Test func everyActionMatchesTheReference() throws {
        let state = SwitcherState.connectedForTests()
        let channel = AudioChannelID(input: 4, source: -65280)
        let cases: [(String, ActionKind)] = [
            ("program", .program(3010)), ("preview", .preview(2)), ("cut", .cut), ("auto", .auto), ("ftb", .fadeToBlack),
            ("dipSource", .dipSource(2002)), ("wipePattern", .wipePattern(7)), ("dveEffect", .dveEffect(27)),
            ("style", .transitionStyle(.dve)), ("previewTransition", .previewTransition),
            ("keyOnAir", .keyOnAir(0, .on)), ("keyFill", .keyFill(0, 3010)), ("keyCut", .keyCut(0, 3011)), ("keyType", .keyType(0, .dve)),
            ("keyRunToA", .keyRunTo(0, .a)), ("keyRunToFull", .keyRunTo(0, .full)), ("keyStoreB", .keyStore(0, .b)),
            ("dskOnAir", .dskOnAir(0, .on)), ("dskAuto", .dskAuto(0)), ("dskFill", .dskFill(0, 3010)), ("dskCut", .dskCut(0, 3011)),
            ("aux", .output(0, 9001)), ("mediaPlayerStill", .still(0, 4)), ("captureStill", .captureStill),
            ("macroRun", .macroRun(12)), ("macroStop", .macroStop), ("macroContinue", .macroContinue),
            ("macroStopRecord", .macroStopRecording), ("macroUserWait", .macroUserWait),
            ("stream", .stream(.on)), ("record", .record(.on)), ("switchDisk", .recordSwitchDisk),
            ("audioMix", .audioMix(channel, .followVideo)), ("resetPeaks", .resetPeaks),
            ("videoMode", .videoMode(13)), ("startupSave", .saveStartupState), ("startupClear", .clearStartupState),
            ("camFocusAuto", .cameraAutoFocus(2)), ("camIrisAuto", .cameraAutoIris(2)), ("camAutoWB", .cameraAutoWhiteBalance(2)),
            ("camRecord", .cameraRecord(2, true)),
        ]
        for (key, action) in cases { try expect(action.commands(for: state), match: key) }
        try expect([ActionKind.transitionPosition(5000)], match: "position")
        try expect([ActionKind.audioGain(channel, -600)], match: "audioGain")
        try expect([ActionKind.masterGain(-600)], match: "masterGain")
        try expect([ActionKind.sendAudioLevels(true)], match: "sendLevels")
        try expect([ActionKind.requestStreamDuration], match: "streamDuration")
        try expect([ActionKind.requestRecordDuration], match: "recordDuration")
        try expect([ActionKind.startRecording(macro: 2, named: "Macro 3")], match: "macroRecord")
    }

    /// Actions that flip or nudge something, starting from a state where the result equals the reference.
    @Test func actionsThatDependOnTheStateMatchTheReference() throws {
        let state = SwitcherState.connectedForTests()
        let channel = AudioChannelID(input: 4, source: -65280)
        func set(_ name: String, size: Int, _ fill: (inout PayloadWriter) -> Void) { _ = state.apply([AtemCommand(name, size: size, fill)]) }
        // Everything off or at a known value first.
        set("TMxP", size: 4) { $0.u8(44, at: 1) }
        set("TDpP", size: 4) { $0.u8(44, at: 1) }
        set("TWpP", size: 20) { $0.u8(44, at: 1) }
        set("TDvP", size: 20) { $0.u8(44, at: 1) }
        set("FtbP", size: 4) { $0.u8(24, at: 1) }
        set("KeBP", size: 20) { _ in }
        set("KeDV", size: 60) { _ in }
        set("KeLm", size: 12) { _ in }
        set("DskP", size: 12) { $0.u8(24, at: 2) }
        set("MRPr", size: 4) { _ in }
        set("MvPr", size: 4) { $0.u8(12, at: 1) }
        set("VuMC", size: 4) { $0.u8(3, at: 1) }
        set("FAMP", size: 20) { _ in }
        set("MOCP", size: 24) { _ in }
        set("AMLP", size: 20) { _ in }
        set("FMPP", size: 4) { _ in }
        set("RMSu", size: 140) { _ in }
        for name in ["AICP", "AILP", "AIXP"] { set(name, size: 40) { $0.u16(4, at: 0); $0.i64(-65280, at: 8) } }
        set("FASP", size: 52) { $0.u16(4, at: 0); $0.i64(-65280, at: 8); $0.u8(7, at: 48); $0.u8(4, at: 49) }

        for (key, style) in [("mixRate", 0), ("dipRate", 1), ("wipeRate", 2), ("dveRate", 3)] {
            set("TrSS", size: 8) { $0.u8(style, at: 3); $0.u8(1, at: 4) }
            try expect(ActionKind.transitionRateStep(1).commands(for: state), match: key)
        }
        let cases: [(String, ActionKind)] = [
            ("ftbRate", .fadeToBlackRateStep(1)), ("selection", .nextKey(0)),
            ("wipeReverse", .wipeReverse), ("wipeFlipFlop", .wipeFlipFlop), ("dveReverse", .dveReverse), ("dveFlipFlop", .dveFlipFlop),
            ("keyFly", .keyFly(0)), ("keyBorder", .keyBorder(0)), ("keyShadow", .keyShadow(0)), ("keyLumaInvert", .keyInvert(0)),
            ("dskTie", .dskTie(0)), ("dskRate", .dskRateStep(0, 1)), ("dskInvert", .dskInvert(0)),
            ("macroLoop", .macroLoop), ("recordCameras", .recordInCameras),
            ("audioEQ", .audioEqualizer(channel)), ("audioCompressor", .audioCompressor(channel)),
            ("audioLimiter", .audioLimiter(channel)), ("audioExpander", .audioExpander(channel)),
            ("masterEQ", .masterEqualizer), ("masterFollowFTB", .masterFollowFade), ("masterCompressor", .masterCompressor),
            ("masterLimiter", .masterLimiter), ("masterAFV", .audioCrossfade),
            ("multiviewSwap", .multiviewSwap), ("multiviewVU", .multiviewMeter(3)),
            ("camColorBars", .cameraColorBars(2)),
        ]
        for (key, action) in cases { try expect(action.commands(for: state), match: key) }
        #expect(ActionKind.multiviewSafeArea.commands(for: state).first?.payload == [0, 0, 1, 0])

        // Cameras report their values in the same shape they are set in.
        _ = state.apply([AtemCommand("CCdP", size: 24) { $0.u8(2, at: 0); $0.u8(1, at: 1); $0.u8(5, at: 2); $0.i32(40000, at: 16) }])
        // 40000 µs is 1/25 s; two steps faster is 1/50 s.
        try expect(ActionKind.cameraShutterStep(2, 2).commands(for: state), match: "camShutter")
        _ = state.apply([AtemCommand("CCdP", size: 24) { $0.u8(2, at: 0); $0.u8(0, at: 1); $0.u8(3, at: 2); $0.u16(922, at: 16) }])
        try expect(ActionKind.cameraIrisStep(2, 1).commands(for: state), match: "camIris")
    }

    @Test func colorPresetsUseTheReferenceLayout() throws {
        let packet = try #require(Self.packets["colorGenerator"])
        let command = try #require(ActionKind.color(1, .green).commands(for: SwitcherState()).first)
        #expect(command.name == packet.name)
        // Same layout as the reference, which is hue 120°, full saturation, half luma.
        #expect(command.payload == [7, 1, 0x04, 0xb0, 0x03, 0xe8, 0x01, 0xf4])
    }

    @Test func blocksSurviveEncodingAndDecoding() {
        let commands = [AtemCommand("CPgI", [0, 0, 0, 2]), AtemCommand("Capt"), AtemCommand("DCut", [0, 0, 0, 0])]
        #expect(AtemCommand.decode(commands.flatMap(\.encoded)) == commands)
        // A truncated packet yields what came before the damage.
        #expect(AtemCommand.decode(Array(commands.flatMap(\.encoded).dropLast(3))) == Array(commands.prefix(2)))
    }
}

final class Token {}

extension SwitcherState {
    /// The state of a real ATEM Mini Pro, with names, network and streaming details removed.
    static func connectedForTests() -> SwitcherState {
        struct Entry: Decodable { let name: String; let hex: String }
        let url = Bundle(for: Token.self).url(forResource: "atem-mini-pro", withExtension: "json")!
        let entries = try! JSONDecoder().decode([Entry].self, from: Data(contentsOf: url))
        let state = SwitcherState()
        _ = state.apply(entries.map { entry in
            let digits = Array(entry.hex.utf8)
            let bytes = stride(from: 0, to: digits.count, by: 2).map { UInt8(String(decoding: digits[$0..<($0 + 2)], as: UTF8.self), radix: 16)! }
            return AtemCommand(entry.name, bytes)
        })
        return state
    }
}
