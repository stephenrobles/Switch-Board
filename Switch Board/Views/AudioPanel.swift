import SwiftUI

struct AudioPanel: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let state = model.state
        let master = state.audioMaster
        VStack(spacing: 12) {
            Panel(title: "Program") {
                HStack(spacing: 12) {
                    FaderRow(gain: master.faderGain, label: "Program") { model.setMasterGain($0) }
                    MasterMeter().frame(width: 150)
                }
                HStack(spacing: 6) {
                    ActionButton("Equalizer", .masterEqualizer, isLit: master.hasEqualizer, height: 28)
                    ActionButton("Compressor", .masterCompressor, isLit: master.hasCompressor, height: 28)
                    ActionButton("Limiter", .masterLimiter, isLit: master.hasLimiter, height: 28)
                    ActionButton("Follow Fade to Black", .masterFollowFade, isLit: master.followsFadeToBlack, height: 28)
                    ActionButton("AFV Crossfade", .audioCrossfade, isLit: master.crossfades, height: 28)
                    ActionButton("Reset Peaks", .resetPeaks, height: 28)
                }
            }
            Panel(title: "Inputs") {
                ForEach(state.orderedAudioChannels) { channel in
                    if channel.id != state.orderedAudioChannels.first?.id { Divider() }
                    ChannelRow(channel: channel, name: state.audioName(channel.id))
                }
            }
        }
        .onAppear { model.beginMetering() }
        .onDisappear { model.endMetering() }
    }
}

private struct ChannelRow: View {
    let channel: AudioChannel
    let name: String
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 12) {
            Text(name).frame(width: 96, alignment: .leading).lineLimit(1)
            HStack(spacing: 6) {
                ActionButton("On", .audioMix(channel.id, .on), isLit: channel.mix == .on, tint: .program, height: 28)
                ActionButton("AFV", .audioMix(channel.id, .followVideo), isLit: channel.mix == .followVideo, height: 28)
                    .opacity(channel.supportedMixes.contains(.followVideo) ? 1 : 0)
                    .disabled(!channel.supportedMixes.contains(.followVideo))
                ActionButton("Mute", .audioMute(channel.id), isLit: channel.mix == .off, height: 28)
            }
            .frame(width: 168)
            FaderRow(gain: channel.faderGain, label: name) { model.setGain($0, for: channel.id) }
            ChannelMeter(id: channel.id).frame(width: 110)
            Menu {
                processing("Equalizer", .audioEqualizer(channel.id), channel.hasEqualizer)
                processing("Expander/Gate", .audioExpander(channel.id), channel.hasExpander)
                processing("Compressor", .audioCompressor(channel.id), channel.hasCompressor)
                processing("Limiter", .audioLimiter(channel.id), channel.hasLimiter)
            } label: {
                Image(systemName: "slider.horizontal.3").accessibilityLabel("Processing for \(name)")
            }
            .menuStyle(.borderlessButton)
            .frame(width: 40)
            .help("Equalizer and dynamics")
        }
    }

    private func processing(_ title: String, _ action: ActionKind, _ isOn: Bool) -> some View {
        Toggle(title, isOn: Binding(get: { isOn }, set: { _ in model.perform(action) }))
    }
}

/// A gain slider from silence to +10 dB. Follows the mouse while dragged and the ATEM otherwise.
private struct FaderRow: View {
    let gain: Int
    let label: String
    let set: (Int) -> Void
    @State private var dragged: Double?

    private static let floor = -60.0

    var body: some View {
        let value = dragged ?? max(Self.floor, Double(gain) / 100)
        HStack(spacing: 8) {
            Slider(value: Binding(get: { value }, set: { new in
                // A little stickiness makes 0 dB easy to hit.
                let snapped = abs(new) < 0.6 ? 0 : new
                dragged = snapped
                set(snapped <= Self.floor ? ActionKind.silence : Int(snapped * 100))
            }), in: Self.floor...10) { isEditing in
                if !isEditing { dragged = nil }
            }
            .controlSize(.small)
            .accessibilityLabel("\(label) level")
            Text(value <= Self.floor ? "-∞" : value.formatted(.number.precision(.fractionLength(1)).sign(strategy: .always(includingZero: false))))
                .font(.callout)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 42, alignment: .trailing)
        }
    }
}

// The meters are their own views so that only they redraw as levels arrive.

private struct MasterMeter: View {
    @Environment(AppModel.self) private var model
    var body: some View { LevelMeter(level: model.meters.master).frame(height: 12) }
}

private struct ChannelMeter: View {
    let id: AudioChannelID
    @Environment(AppModel.self) private var model
    var body: some View { LevelMeter(level: model.meters.channels[id] ?? .init()).frame(height: 12) }
}

struct LevelMeter: View {
    let level: AudioMeters.Level

    var body: some View {
        Canvas { context, size in
            let height = (size.height - 2) / 2
            for (row, value) in [level.left, level.right].enumerated() {
                let bar = CGRect(x: 0, y: CGFloat(row) * (height + 2), width: size.width, height: height)
                context.fill(Path(bar), with: .color(.black.opacity(0.5)))
                let fraction = min(1, max(0, (value + 60) / 60))
                let lit = CGRect(x: 0, y: bar.minY, width: size.width * fraction, height: height)
                context.fill(Path(lit), with: .linearGradient(
                    Gradient(stops: [.init(color: .preview, location: 0), .init(color: .preview, location: 0.65),
                                     .init(color: .armed, location: 0.8), .init(color: .program, location: 0.95)]),
                    startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)))
            }
        }
        .accessibilityHidden(true)
    }
}
