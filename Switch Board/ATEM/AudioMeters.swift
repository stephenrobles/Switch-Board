import Observation

/// Audio levels, kept apart from `SwitcherState` because they arrive many times a second and only
/// the meters should redraw for them.
@Observable
final class AudioMeters {
    /// Decibels, left and right.
    struct Level: Equatable {
        var left = -100.0
        var right = -100.0
    }

    private(set) var channels: [AudioChannelID: Level] = [:]
    private(set) var master = Level()

    func apply(_ commands: [AtemCommand]) {
        for command in commands {
            let p = PayloadReader(command.payload)
            switch command.name {
            case "FMLv":
                channels[AudioChannelID(input: p.u16(8), source: p.i64(0))] = level(p, 32)
            case "FDLv":
                master = level(p, 20)
            default:
                break
            }
        }
    }

    func reset() {
        channels = [:]
        master = Level()
    }

    private func level(_ p: PayloadReader, _ offset: Int) -> Level {
        Level(left: Double(p.i16(offset)) / 100, right: Double(p.i16(offset + 2)) / 100)
    }
}
