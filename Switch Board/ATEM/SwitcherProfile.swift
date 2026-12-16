import Foundation

/// What an ATEM has, as opposed to what it is doing: the names and counts the list of actions is
/// built from. Remembered between launches, so shortcuts can be edited with the ATEM switched off.
nonisolated struct SwitcherProfile: Codable, Equatable, Sendable {
    struct NamedChannel: Codable, Equatable, Sendable {
        var id: AudioChannelID
        var name: String
        var supportsFollowVideo: Bool
    }

    struct MeterWindow: Codable, Equatable, Sendable {
        var index: Int
        var name: String
    }

    var modelName: String
    var sources: [SourceInfo]
    var keyerCount: Int
    var downstreamKeyerCount: Int
    var outputCount: Int
    var mediaPlayerCount: Int
    var stillNames: [String]
    var macroNames: [String]
    var audioChannels: [NamedChannel]
    var dveEffects: [Int]
    var videoModes: [Int]
    var framesPerSecond: Int
    var colorCount: Int
    var cameras: [Int]
    var meterWindows: [MeterWindow]
    var hasSafeArea: Bool
    var canStream: Bool
    var canRecord: Bool

    var switchableSources: [SourceInfo] { sources.filter(\.isSwitchable) }
    var keySources: [SourceInfo] { sources.filter(\.canFeedKey) }
    var outputSources: [SourceInfo] { sources.filter(\.canFeedOutput) }

    /// "ATEM Mini Pro" as it comes out of the box, used until an ATEM has been connected once.
    static let atemMiniPro: SwitcherProfile = {
        func source(_ id: Int, _ name: String, _ short: String, _ port: Int, _ availability: Int, _ mixEffects: Int) -> SourceInfo {
            SourceInfo(id: id, name: name, shortName: short, portType: port, availability: availability, mixEffects: mixEffects)
        }
        let cameras = (1...4).map { source($0, "Camera \($0)", "CAM\($0)", 0, 0x11, 1) }
        let embedded: Int64 = -65280
        return SwitcherProfile(
            modelName: "ATEM Mini Pro",
            sources: cameras + [
                source(3010, "Media Player 1", "MP1", 4, 0x10, 1),
                source(3011, "Media Player 1 Key", "MP1K", 5, 0x10, 1),
                source(2001, "Color 1", "COL1", 3, 0, 1),
                source(2002, "Color 2", "COL2", 3, 0, 1),
                source(1000, "Color Bars", "BARS", 2, 0x10, 1),
                source(0, "Black", "BLK", 1, 0x10, 1),
                source(SourceID.program, "Program", "PGM", 128, 0x01, 0),
                source(SourceID.preview, "Preview", "PVW", 128, 0x01, 0),
                source(SourceID.multiView, "Multi View", "MVW", 131, 0x01, 0),
                source(11001, "Camera 1 Direct", "DIR", 7, 0x01, 0),
            ],
            keyerCount: 1, downstreamKeyerCount: 1, outputCount: 1, mediaPlayerCount: 1,
            stillNames: Array(repeating: "", count: 20),
            macroNames: Array(repeating: "", count: 100),
            audioChannels: (1...4).map { NamedChannel(id: .init(input: $0, source: embedded), name: "Camera \($0)", supportsFollowVideo: true) }
                + (1...2).map { NamedChannel(id: .init(input: 1300 + $0, source: embedded), name: "Mic \($0)", supportsFollowVideo: false) },
            dveEffects: Array(16...31) + [34],
            videoModes: [8, 9, 10, 11, 26, 12, 13, 27], framesPerSecond: 30,
            colorCount: 2, cameras: [1, 2, 3, 4],
            meterWindows: [MeterWindow(index: 1, name: "Program")]
                + (1...4).map { MeterWindow(index: $0 + 1, name: "Camera \($0)") },
            hasSafeArea: true, canStream: true, canRecord: true
        )
    }()
}

extension SwitcherState {
    var profile: SwitcherProfile {
        let channels = orderedAudioChannels
        return SwitcherProfile(
            modelName: modelName,
            sources: orderedSources,
            keyerCount: keyers.count,
            downstreamKeyerCount: downstreamKeyers.count,
            outputCount: outputs.count,
            mediaPlayerCount: mediaPlayers.count,
            stillNames: stills.map(\.name),
            macroNames: macros.map { $0.isUsed ? $0.name : "" },
            audioChannels: channels.map { channel in
                .init(id: channel.id, name: audioName(channel.id), supportsFollowVideo: channel.supportedMixes.contains(.followVideo))
            },
            dveEffects: dveEffects,
            videoModes: videoModes,
            framesPerSecond: framesPerSecond,
            colorCount: colorCount,
            cameras: cameras.isEmpty ? [] : orderedSources.filter(\.isInput).map(\.id),
            meterWindows: multiview.windows.filter(\.value.supportsMeter).sorted { $0.key < $1.key }
                .map { .init(index: $0.key, name: source($0.value.source).name) },
            hasSafeArea: multiview.windows.values.contains(where: \.supportsSafeArea),
            canStream: supportsStreaming,
            canRecord: supportsRecording
        )
    }

    /// Inputs carry the video input's name. The ATEM has no name for its analogue inputs, numbered from 1301.
    func audioName(_ id: AudioChannelID) -> String {
        let base: String
        if let source = sources[id.input] {
            base = source.name
        } else if (1301...1399).contains(id.input) {
            base = "Mic \(id.input - 1300)"
        } else if (2001...2099).contains(id.input) {
            base = "Media Player \(id.input - 2000)"
        } else {
            base = "Audio \(id.input)"
        }
        // A stereo input split into two mono channels shows up as two sources.
        let siblings = audioChannels.keys.filter { $0.input == id.input }.sorted()
        guard siblings.count > 1, let position = siblings.firstIndex(of: id) else { return base }
        return "\(base) \(position == 0 ? "Left" : "Right")"
    }
}
