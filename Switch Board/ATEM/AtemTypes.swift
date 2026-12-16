import Foundation

/// Source numbers are fixed across the ATEM range.
nonisolated enum SourceID {
    static let black = 0
    static let program = 10010
    static let preview = 10011
    static let multiView = 9001
    static let recordingStatus = 9101
    static let streamingStatus = 9102
    static let audioStatus = 9103
}

nonisolated struct SourceInfo: Codable, Hashable, Identifiable, Sendable {
    var id: Int
    var name: String
    var shortName: String
    /// 0 is a physical input; the rest are generated inside the ATEM.
    var portType: Int
    /// Bit 0: can go to an HDMI/aux output. Bit 4: can feed a key.
    var availability: Int
    /// Bit 0: can be put on program and preview.
    var mixEffects: Int

    var isInput: Bool { portType == 0 }
    var isSwitchable: Bool { mixEffects & 1 != 0 }
    var canFeedOutput: Bool { availability & 0x01 != 0 }
    /// Key fills and cuts take anything that can go on program, plus the media player's key channel.
    var canFeedKey: Bool { isSwitchable || availability & 0x10 != 0 }
    var label: String { shortName.isEmpty ? name : shortName }
}

nonisolated enum TransitionStyle: Int, Codable, CaseIterable, Sendable {
    case mix, dip, wipe, dve, sting

    var title: String {
        switch self {
        case .mix: "Mix"
        case .dip: "Dip"
        case .wipe: "Wipe"
        case .dve: "DVE"
        case .sting: "Sting"
        }
    }
}

nonisolated enum KeyType: Int, Codable, CaseIterable, Sendable {
    case luma, chroma, pattern, dve

    var title: String {
        switch self {
        case .luma: "Luma"
        case .chroma: "Chroma"
        case .pattern: "Pattern"
        case .dve: "Picture in Picture"
        }
    }
}

nonisolated enum KeyFrame: Int, Codable, CaseIterable, Sendable {
    case a = 1, b = 2, full = 3

    var title: String {
        switch self {
        case .a: "Key Frame A"
        case .b: "Key Frame B"
        case .full: "Full Screen"
        }
    }
}

nonisolated enum ScreenCorner: String, Codable, CaseIterable, Sendable {
    case topLeft, topRight, bottomLeft, bottomRight

    var title: String {
        switch self {
        case .topLeft: "Top Left"
        case .topRight: "Top Right"
        case .bottomLeft: "Bottom Left"
        case .bottomRight: "Bottom Right"
        }
    }

    var symbol: String {
        switch self {
        case .topLeft: "rectangle.inset.topleft.filled"
        case .topRight: "rectangle.inset.topright.filled"
        case .bottomLeft: "rectangle.inset.bottomleft.filled"
        case .bottomRight: "rectangle.inset.bottomright.filled"
        }
    }
}

nonisolated enum AudioMix: Int, Codable, CaseIterable, Sendable {
    case off = 1, on = 2, followVideo = 4

    var title: String {
        switch self {
        case .off: "Off"
        case .on: "On"
        case .followVideo: "Follow Video"
        }
    }
}

/// A Fairlight input plus the source within it (a stereo input has one, a split one has two).
nonisolated struct AudioChannelID: Codable, Hashable, Comparable, Sendable {
    var input: Int
    var source: Int64

    /// Split inputs count up from the left channel (-256) to the right (-255).
    static func < (a: AudioChannelID, b: AudioChannelID) -> Bool {
        (a.input, a.source) < (b.input, b.source)
    }
}

nonisolated enum VideoStandard {
    static let names: [Int: String] = [
        0: "525i59.94 NTSC", 1: "625i50 PAL", 2: "525i59.94 16:9", 3: "625i50 16:9",
        4: "720p50", 5: "720p59.94", 6: "1080i50", 7: "1080i59.94",
        8: "1080p23.98", 9: "1080p24", 10: "1080p25", 11: "1080p29.97", 12: "1080p50", 13: "1080p59.94",
        14: "2160p23.98", 15: "2160p24", 16: "2160p25", 17: "2160p29.97", 18: "2160p50", 19: "2160p59.94",
        20: "4320p23.98", 21: "4320p24", 22: "4320p25", 23: "4320p29.97", 24: "4320p50", 25: "4320p59.94",
        26: "1080p30", 27: "1080p60",
    ]

    static func name(_ mode: Int) -> String { names[mode] ?? "Video mode \(mode)" }

    /// Whole frames per second, for showing and setting transition lengths.
    static func framesPerSecond(_ mode: Int) -> Int {
        switch mode {
        case 1, 3, 6, 10, 16, 22: 25
        case 8, 9, 14, 15, 20, 21: 24
        case 4, 12, 18, 24: 50
        case 5, 13, 19, 25, 27: 60
        default: 30
        }
    }
}

nonisolated enum WipePattern {
    static let names = [
        "Left to Right", "Top to Bottom", "Horizontal Barn Door", "Vertical Barn Door", "Corners In",
        "Rectangle Iris", "Diamond Iris", "Circle Iris", "Top Left Box", "Top Right Box", "Bottom Right Box",
        "Bottom Left Box", "Top Center Box", "Right Center Box", "Bottom Center Box", "Left Center Box",
        "Top Left Diagonal", "Top Right Diagonal",
    ]
}

nonisolated enum DVEEffect {
    static let names: [Int: String] = [
        0: "Swoosh Top Left", 1: "Swoosh Top", 2: "Swoosh Top Right", 3: "Swoosh Left", 4: "Swoosh Right",
        5: "Swoosh Bottom Left", 6: "Swoosh Bottom", 7: "Swoosh Bottom Right",
        8: "Spin Clockwise Top Left", 9: "Spin Clockwise Top Right", 10: "Spin Clockwise Bottom Left",
        11: "Spin Clockwise Bottom Right", 12: "Spin Counterclockwise Top Left", 13: "Spin Counterclockwise Top Right",
        14: "Spin Counterclockwise Bottom Left", 15: "Spin Counterclockwise Bottom Right",
        16: "Squeeze Top Left", 17: "Squeeze Top", 18: "Squeeze Top Right", 19: "Squeeze Left", 20: "Squeeze Right",
        21: "Squeeze Bottom Left", 22: "Squeeze Bottom", 23: "Squeeze Bottom Right",
        24: "Push Top Left", 25: "Push Top", 26: "Push Top Right", 27: "Push Left", 28: "Push Right",
        29: "Push Bottom Left", 30: "Push Bottom", 31: "Push Bottom Right",
        32: "Graphic Clockwise Spin", 33: "Graphic Counterclockwise Spin", 34: "Graphic Logo Wipe",
    ]
}
