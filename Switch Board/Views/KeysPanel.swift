import SwiftUI

struct KeysPanel: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let state = model.state
        HStack(alignment: .top, spacing: 12) {
            ForEach(0..<state.keyers.count, id: \.self) { key in
                UpstreamKeyPanel(key: key, keyer: state.keyers[key], title: state.keyers.count == 1 ? "Upstream Key" : "Upstream Key \(key + 1)")
            }
            VStack(spacing: 12) {
                ForEach(0..<state.downstreamKeyers.count, id: \.self) { key in
                    DownstreamKeyPanel(key: key, keyer: state.downstreamKeyers[key], title: state.downstreamKeyers.count == 1 ? "Downstream Key" : "Downstream Key \(key + 1)")
                }
            }
        }
    }
}

private struct UpstreamKeyPanel: View {
    let key: Int
    let keyer: KeyerState
    let title: String
    @Environment(AppModel.self) private var model

    private var hasDVE: Bool { !model.profile.dveEffects.isEmpty }

    var body: some View {
        Panel(title: title) {
            HStack(spacing: 6) {
                ActionButton("On Air", .keyOnAir(key, .toggle), isLit: keyer.isOnAir, tint: .program, height: 52)
                ForEach(KeyType.allCases.filter { $0 != .dve || hasDVE }, id: \.self) { type in
                    ActionButton(type == .dve ? "PiP" : type.title, .keyType(key, type), isLit: keyer.type == type, height: 52)
                }
            }
            HStack(spacing: 12) {
                SourcePicker(title: "Fill", sources: model.profile.keySources, selected: keyer.fill) { .keyFill(key, $0) }
                if keyer.type == .luma {
                    SourcePicker(title: "Key", sources: model.profile.keySources, selected: keyer.cut) { .keyCut(key, $0) }
                }
            }
            if keyer.type == .luma {
                ActionButton("Invert Key", .keyInvert(key), isLit: keyer.isLumaInverted, height: 28)
            }
            if hasDVE, keyer.type == .dve || keyer.isFlying {
                HStack(spacing: 6) {
                    ForEach(ScreenCorner.allCases, id: \.self) { corner in
                        ActionButton(corner.title, .keyCorner(key, corner), symbol: corner.symbol, height: 32)
                    }
                    ActionButton("Smaller", .keySizeStep(key, -1), symbol: "minus", height: 32)
                    ActionButton("Larger", .keySizeStep(key, 1), symbol: "plus", height: 32)
                }
                HStack(spacing: 6) {
                    ActionButton("Border", .keyBorder(key), isLit: keyer.hasBorder, height: 28)
                    ActionButton("Shadow", .keyShadow(key), isLit: keyer.hasShadow, height: 28)
                }
            }
            if hasDVE {
                HStack(spacing: 6) {
                    if keyer.type != .dve { ActionButton("Flying Key", .keyFly(key), isLit: keyer.isFlying, height: 28) }
                    ActionButton("Run to A", .keyRunTo(key, .a), height: 28)
                    ActionButton("Run to B", .keyRunTo(key, .b), height: 28)
                    ActionButton("Run to Full", .keyRunTo(key, .full), height: 28)
                }
                HStack(spacing: 6) {
                    ActionButton("Store A", .keyStore(key, .a), height: 28)
                    ActionButton("Store B", .keyStore(key, .b), height: 28)
                }
            }
        }
    }
}

private struct DownstreamKeyPanel: View {
    let key: Int
    let keyer: DownstreamKeyerState
    let title: String
    @Environment(AppModel.self) private var model

    var body: some View {
        Panel(title: title) {
            HStack(spacing: 6) {
                ActionButton("On Air", .dskOnAir(key, .toggle), isLit: keyer.isOnAir, tint: .program, height: 52)
                ActionButton("Auto", .dskAuto(key), isLit: keyer.isRunning, tint: .program, height: 52)
                ActionButton("Tie", .dskTie(key), isLit: keyer.isTied, height: 52)
                ActionButton("Invert", .dskInvert(key), isLit: keyer.isInverted, height: 52)
            }
            HStack(spacing: 12) {
                SourcePicker(title: "Fill", sources: model.profile.keySources, selected: keyer.fill) { .dskFill(key, $0) }
                SourcePicker(title: "Key", sources: model.profile.keySources, selected: keyer.cut) { .dskCut(key, $0) }
            }
            DurationRow(title: "Duration", frames: keyer.rate, framesPerSecond: model.state.framesPerSecond) { .dskRateStep(key, $0) }
        }
    }
}
