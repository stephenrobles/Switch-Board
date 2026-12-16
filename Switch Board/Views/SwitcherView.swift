import SwiftUI

/// The whole control surface for a connected ATEM.
struct SwitcherView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("detailTab") private var tab = DetailTab.keys

    var body: some View {
        VStack(spacing: 0) {
            if !model.isReady { ReconnectingBanner() }
            VStack(spacing: 12) {
                HStack(alignment: .top, spacing: 12) {
                    BusPanel()
                    TransitionPanel().frame(width: 296)
                }
                .fixedSize(horizontal: false, vertical: true)
                Picker("Section", selection: $tab) {
                    ForEach(DetailTab.allCases.filter { $0.isAvailable(model.profile) }, id: \.self) { Text($0.title) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                ScrollView { detail.padding(.bottom, 12) }
                    .scrollBounceBehavior(.basedOnSize)
            }
            .padding([.horizontal, .top], 12)
            .disabled(!model.isReady)
            StatusBar()
        }
    }

    @ViewBuilder private var detail: some View {
        switch tab {
        case .keys: KeysPanel()
        case .audio: AudioPanel()
        case .media: MediaPanel()
        case .macros: MacrosPanel()
        case .output: OutputPanel()
        case .cameras: CamerasPanel()
        }
    }
}

enum DetailTab: String, CaseIterable {
    case keys, audio, media, macros, output, cameras

    var title: String {
        switch self {
        case .keys: "Keys"
        case .audio: "Audio"
        case .media: "Media"
        case .macros: "Macros"
        case .output: "Output & Recording"
        case .cameras: "Cameras"
        }
    }

    func isAvailable(_ profile: SwitcherProfile) -> Bool {
        switch self {
        case .macros: !profile.macroNames.isEmpty
        case .cameras: !profile.cameras.isEmpty
        default: true
        }
    }
}

private struct ReconnectingBanner: View {
    var body: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text("Lost the connection to the ATEM. Trying to reconnect…").fontWeight(.medium)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(Color.program.opacity(0.55))
    }
}

/// Program and Preview rows.
private struct BusPanel: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let state = model.state
        let live = state.liveSources
        VStack(spacing: 12) {
            Panel(title: "Program") {
                rows { source, height in
                    ActionButton(source.name, .program(source.id), isLit: source.id == state.program, tint: .program, height: height)
                }
            }
            Panel(title: "Preview") {
                rows { source, height in
                    ActionButton(source.name, .preview(source.id), isLit: source.id == state.preview,
                                 tint: state.transition.isRunning && live.contains(source.id) ? .program : .preview, height: height)
                }
            }
        }
    }

    /// Big buttons for the cameras and other inputs, small ones for everything made inside the ATEM.
    @ViewBuilder private func rows(@ViewBuilder _ button: @escaping (SourceInfo, CGFloat) -> some View) -> some View {
        let sources = model.profile.switchableSources
        let inputs = sources.filter(\.isInput)
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: min(8, max(4, inputs.count))), spacing: 6) {
            ForEach(inputs) { button($0, 62) }
        }
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 6)], spacing: 6) {
            ForEach(sources.filter { !$0.isInput }) { button($0, 30) }
        }
    }
}

private struct TransitionPanel: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let state = model.state
        let transition = state.transition
        Panel(title: "Transition") {
            HStack(spacing: 6) {
                ForEach(styles, id: \.self) { style in
                    ActionButton(style.title, .transitionStyle(style), isLit: transition.style == style, height: 28)
                }
            }
            HStack(spacing: 6) {
                ActionButton("Background", .nextBackground, isLit: transition.selection & 1 != 0, height: 28)
                ForEach(0..<state.keyers.count, id: \.self) { key in
                    ActionButton(state.keyers.count == 1 ? "Key" : "Key \(key + 1)", .nextKey(key), isLit: transition.selection & (2 << key) != 0, height: 28)
                }
                ActionButton("Preview", .previewTransition, isLit: transition.isPreviewing, tint: .program, height: 28)
            }
            HStack(spacing: 6) {
                ActionButton("Cut", .cut, height: 58)
                ActionButton("Auto", .auto, isLit: transition.isRunning, tint: .program, height: 58)
                ActionButton("Fade to Black", .fadeToBlack, isLit: state.fadeToBlack.isBlack || state.fadeToBlack.isRunning, tint: .program, height: 58)
            }
            TransitionSlider()
            DurationRow(title: "Duration", frames: transition.rate, framesPerSecond: state.framesPerSecond) { .transitionRateStep($0) }
            DurationRow(title: "Fade to Black", frames: state.fadeToBlack.rate, framesPerSecond: state.framesPerSecond) { .fadeToBlackRateStep($0) }
            styleOptions(transition)
        }
    }

    private var styles: [TransitionStyle] {
        TransitionStyle.allCases.filter {
            $0 == model.state.transition.style || ($0 != .sting && ($0 != .dve || !model.profile.dveEffects.isEmpty))
        }
    }

    @ViewBuilder private func styleOptions(_ transition: TransitionState) -> some View {
        switch transition.style {
        case .mix, .sting:
            EmptyView()
        case .dip:
            SourcePicker(title: "Dip to", sources: model.profile.switchableSources, selected: transition.dipSource) { .dipSource($0) }
        case .wipe:
            Picker("Pattern", selection: Binding(get: { transition.wipePattern }, set: { model.perform(.wipePattern($0)) })) {
                ForEach(Array(WipePattern.names.enumerated()), id: \.offset) { Text($0.element).tag($0.offset) }
            }
            HStack(spacing: 6) {
                ActionButton("Reverse", .wipeReverse, isLit: transition.wipeReversed, height: 26)
                ActionButton("Flip-Flop", .wipeFlipFlop, isLit: transition.wipeFlipFlop, height: 26)
            }
        case .dve:
            Picker("Effect", selection: Binding(get: { transition.dveEffect }, set: { model.perform(.dveEffect($0)) })) {
                ForEach(model.profile.dveEffects, id: \.self) { Text(DVEEffect.names[$0] ?? "Effect \($0)").tag($0) }
            }
            HStack(spacing: 6) {
                ActionButton("Reverse", .dveReverse, isLit: transition.dveReversed, height: 26)
                ActionButton("Flip-Flop", .dveFlipFlop, isLit: transition.dveFlipFlop, height: 26)
            }
        }
    }
}

struct DurationRow: View {
    let title: String
    /// Nil when the length isn't a number that can be set.
    let frames: Int?
    let framesPerSecond: Int
    let step: (Int) -> ActionKind

    @Environment(AppModel.self) private var model

    var body: some View {
        if let frames {
            HStack {
                Text(title).foregroundStyle(.secondary)
                Spacer()
                Text("\((Double(frames) / Double(framesPerSecond)).formatted(.number.precision(.fractionLength(1)))) s")
                    .monospacedDigit()
                Text("\(frames) frames").foregroundStyle(.tertiary).monospacedDigit()
                Stepper(title) { model.perform(step(1)) } onDecrement: { model.perform(step(-1)) }
                    .labelsHidden()
            }
            .font(.callout)
        }
    }
}

/// The T-bar: drag all the way across to finish the transition by hand.
private struct TransitionSlider: View {
    @Environment(AppModel.self) private var model
    @State private var dragged: Double?
    @State private var origin: Double?
    /// Set when a drag has reached the end, until the mouse is released.
    @State private var isFinished = false

    private let knobWidth: CGFloat = 22

    var body: some View {
        GeometryReader { geometry in
            let travel = max(1, geometry.size.width - knobWidth)
            let fraction = dragged ?? Double(model.state.transition.position) / 10000
            ZStack(alignment: .leading) {
                Capsule().fill(.black.opacity(0.5)).frame(height: 6)
                Capsule().fill(Color.armed).frame(width: knobWidth / 2 + travel * fraction, height: 6)
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Color(white: 0.75))
                    .frame(width: knobWidth, height: 26)
                    .offset(x: travel * fraction)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { drag in
                        guard !isFinished else { return }
                        // Only the distance moved counts, so a click can't make the picture jump.
                        let origin = origin ?? Double(model.state.transition.position) / 10000
                        self.origin = origin
                        let value = min(1, max(0, origin + Double(drag.translation.width) / travel))
                        if value >= 0.995 {
                            isFinished = true
                            dragged = nil
                            model.setTransitionPosition(1)
                        } else {
                            dragged = value
                            model.setTransitionPosition(value)
                        }
                    }
                    .onEnded { _ in
                        dragged = nil
                        origin = nil
                        isFinished = false
                    }
            )
        }
        .frame(height: 28)
        .help("Drag across to run the transition by hand")
        .accessibilityElement()
        .accessibilityLabel("Transition position")
        .accessibilityValue("\(model.state.transition.position / 100) percent")
        .accessibilityAdjustableAction { direction in
            let step = direction == .increment ? 0.1 : -0.1
            model.setTransitionPosition(min(1, max(0, Double(model.state.transition.position) / 10000 + step)))
        }
    }
}

private struct StatusBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let state = model.state
        HStack(spacing: 16) {
            if let last = model.lastAction {
                Label(last.title, systemImage: last.isProblem ? "exclamationmark.triangle.fill" : "checkmark")
                    .foregroundStyle(last.isProblem ? AnyShapeStyle(.yellow) : AnyShapeStyle(.secondary))
            } else {
                Text("Right-click any button to set its keyboard shortcut").foregroundStyle(.secondary)
            }
            Spacer()
            // While the connection is lost these would be out of date.
            if model.isReady {
                if state.macroStatus.isRunning { Label("Macro running", systemImage: "play.fill") }
                if state.stream.isActive { Label("On air \(state.stream.duration)", systemImage: "dot.radiowaves.left.and.right").foregroundStyle(Color.program) }
                if state.recording.isActive { Label("Recording \(state.recording.duration)", systemImage: "record.circle").foregroundStyle(Color.program) }
            }
        }
        .font(.callout)
        .monospacedDigit()
        .lineLimit(1)
        .padding(.horizontal, 14)
        .frame(height: 30)
        .background(.black.opacity(0.35))
    }
}
