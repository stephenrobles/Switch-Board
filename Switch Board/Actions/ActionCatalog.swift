import Foundation

nonisolated enum ActionCategory: String, CaseIterable, Identifiable, Sendable {
    case switching, transitions, keys, downstreamKeys, audio, media, macros, streaming, outputs, cameras, settings, app

    var id: String { rawValue }

    var title: String {
        switch self {
        case .switching: "Program & Preview"
        case .transitions: "Transitions"
        case .keys: "Upstream Keys"
        case .downstreamKeys: "Downstream Keys"
        case .audio: "Audio"
        case .media: "Media & Colors"
        case .macros: "Macros"
        case .streaming: "Stream & Record"
        case .outputs: "Outputs & MultiView"
        case .cameras: "Cameras"
        case .settings: "ATEM Settings"
        case .app: "Switch Board"
        }
    }

    var symbol: String {
        switch self {
        case .switching: "rectangle.on.rectangle"
        case .transitions: "arrow.left.arrow.right"
        case .keys: "square.2.layers.3d"
        case .downstreamKeys: "square.2.layers.3d.bottom.filled"
        case .audio: "speaker.wave.2"
        case .media: "photo.on.rectangle"
        case .macros: "list.number"
        case .streaming: "dot.radiowaves.left.and.right"
        case .outputs: "rectangle.split.2x2"
        case .cameras: "video"
        case .settings: "gearshape"
        case .app: "macwindow"
        }
    }
}

nonisolated struct ActionItem: Identifiable, Sendable {
    let kind: ActionKind
    let title: String
    let category: ActionCategory
    /// The heading it sits under within its category.
    let group: String

    var id: String { kind.id }
}

/// Every action the ATEM has, named after its own inputs, stills and macros.
nonisolated struct ActionCatalog: Sendable {
    struct Group: Identifiable, Sendable {
        let title: String
        let items: [ActionItem]
        var id: String { title }
    }

    let items: [ActionItem]
    private let byID: [String: ActionItem]

    init(profile: SwitcherProfile) {
        var builder = Builder(profile: profile)
        builder.addAll()
        items = builder.items
        byID = Dictionary(builder.items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    subscript(id: String) -> ActionItem? { byID[id] }

    /// The action a script asks for, by title in any case or by ID.
    func item(named name: String) -> ActionItem? {
        byID[name] ?? items.first { $0.title.caseInsensitiveCompare(name) == .orderedSame }
    }

    /// What a script should call an action: its title, unless inputs with the same name make two alike.
    func scriptName(_ item: ActionItem) -> String {
        self.item(named: item.title)?.id == item.id ? item.title : item.id
    }

    /// The items in a category (or all of them), under their headings, in the order they were added.
    func groups(in category: ActionCategory?, matching search: String = "") -> [Group] {
        let words = search.split(separator: " ").map(String.init)
        var order: [String] = []
        var grouped: [String: [ActionItem]] = [:]
        for item in items where category == nil || item.category == category {
            let haystack = "\(item.title) \(item.group) \(item.category.title)"
            guard words.allSatisfy({ haystack.localizedCaseInsensitiveContains($0) }) else { continue }
            let heading = category == nil ? "\(item.category.title): \(item.group)" : item.group
            if grouped[heading] == nil { order.append(heading) }
            grouped[heading, default: []].append(item)
        }
        return order.map { Group(title: $0, items: grouped[$0] ?? []) }
    }
}

private nonisolated struct Builder {
    let profile: SwitcherProfile
    var items: [ActionItem] = []
    private var category = ActionCategory.switching
    private var group = ""

    init(profile: SwitcherProfile) { self.profile = profile }

    private mutating func section(_ category: ActionCategory, _ group: String) {
        self.category = category
        self.group = group
    }

    private mutating func add(_ kind: ActionKind, _ title: String) {
        items.append(ActionItem(kind: kind, title: title, category: category, group: group))
    }

    private mutating func addSwitch(_ title: String, on: String = "On", off: String = "Off", _ kind: (SwitchChange) -> ActionKind) {
        add(kind(.toggle), "\(title) \(on)/\(off)")
        add(kind(.on), "\(title) \(on)")
        add(kind(.off), "\(title) \(off)")
    }

    private mutating func addSteps(_ title: String, up: String = "Up", down: String = "Down", _ kind: (Int) -> ActionKind) {
        add(kind(1), "\(title) \(up)")
        add(kind(-1), "\(title) \(down)")
    }

    mutating func addAll() {
        addSwitching()
        addTransitions()
        addKeys()
        addDownstreamKeys()
        addAudio()
        addMedia()
        addMacros()
        addStreaming()
        addOutputs()
        addCameras()
        addSettings()
        section(.app, "Windows")
        for action in AppAction.allCases { add(.app(action), action.title) }
    }

    private mutating func addSwitching() {
        section(.switching, "Switch")
        add(.cut, "Cut")
        add(.auto, "Auto")
        add(.fadeToBlack, "Fade to Black")
        section(.switching, "Preview")
        for source in profile.switchableSources { add(.preview(source.id), "Preview \(source.name)") }
        section(.switching, "Program (cuts straight to it)")
        for source in profile.switchableSources { add(.program(source.id), "Program \(source.name)") }
        section(.switching, "Auto to (runs the transition to it)")
        for source in profile.switchableSources { add(.autoTo(source.id), "Auto to \(source.name)") }
    }

    private mutating func addTransitions() {
        section(.transitions, "Style")
        for style in TransitionStyle.allCases where style != .sting && (style != .dve || !profile.dveEffects.isEmpty) {
            add(.transitionStyle(style), "\(style.title) Transition")
        }
        add(.previewTransition, "Preview Transition On/Off")
        section(.transitions, "Next Transition")
        add(.nextBackground, "Include Background")
        for key in 0..<profile.keyerCount { add(.nextKey(key), "Include \(keyName(key))") }
        section(.transitions, "Duration")
        for tenths in [5, 10, 15, 20, 30] {
            add(.transitionRate(tenths), "Set to \((Double(tenths) / 10).formatted()) s")
        }
        addSteps("Duration", up: "Longer (1 frame)", down: "Shorter (1 frame)") { .transitionRateStep($0) }
        addSteps("Fade to Black", up: "Longer (1 frame)", down: "Shorter (1 frame)") { .fadeToBlackRateStep($0) }
        section(.transitions, "Dip Source")
        for source in profile.switchableSources { add(.dipSource(source.id), "Dip to \(source.name)") }
        section(.transitions, "Wipe")
        add(.wipeReverse, "Wipe Reverse On/Off")
        add(.wipeFlipFlop, "Wipe Flip-Flop On/Off")
        for (pattern, name) in WipePattern.names.enumerated() { add(.wipePattern(pattern), "Wipe \(name)") }
        guard !profile.dveEffects.isEmpty else { return }
        section(.transitions, "DVE")
        add(.dveReverse, "DVE Reverse On/Off")
        add(.dveFlipFlop, "DVE Flip-Flop On/Off")
        for effect in profile.dveEffects { add(.dveEffect(effect), "DVE \(DVEEffect.names[effect] ?? "Effect \(effect)")") }
    }

    private func keyName(_ key: Int) -> String { profile.keyerCount == 1 ? "Key" : "Key \(key + 1)" }
    private func downstreamKeyName(_ key: Int) -> String { profile.downstreamKeyerCount == 1 ? "DSK" : "DSK \(key + 1)" }

    private mutating func addKeys() {
        for key in 0..<profile.keyerCount {
            let name = keyName(key)
            section(.keys, "\(name) On Air")
            addSwitch(name) { .keyOnAir(key, $0) }
            section(.keys, "\(name) Type")
            for type in KeyType.allCases where type != .dve || !profile.dveEffects.isEmpty {
                add(.keyType(key, type), "\(name) Type: \(type.title)")
            }
            add(.keyInvert(key), "\(name) Invert Luma Key On/Off")
            if !profile.dveEffects.isEmpty {
                section(.keys, "\(name) Picture in Picture")
                for corner in ScreenCorner.allCases { add(.keyCorner(key, corner), "\(name) to \(corner.title)") }
                addSteps(name, up: "Larger", down: "Smaller") { .keySizeStep(key, $0) }
                add(.keyBorder(key), "\(name) Border On/Off")
                add(.keyShadow(key), "\(name) Shadow On/Off")
                add(.keyFly(key), "\(name) Flying Key On/Off")
                for frame in KeyFrame.allCases { add(.keyRunTo(key, frame), "\(name) Run to \(frame.title)") }
                for frame in [KeyFrame.a, .b] { add(.keyStore(key, frame), "\(name) Store \(frame.title)") }
            }
            section(.keys, "\(name) Fill Source")
            for source in profile.keySources { add(.keyFill(key, source.id), "\(name) Fill: \(source.name)") }
            section(.keys, "\(name) Key Source")
            for source in profile.keySources { add(.keyCut(key, source.id), "\(name) Key: \(source.name)") }
        }
    }

    private mutating func addDownstreamKeys() {
        for key in 0..<profile.downstreamKeyerCount {
            let name = downstreamKeyName(key)
            section(.downstreamKeys, "\(name) On Air")
            addSwitch(name) { .dskOnAir(key, $0) }
            add(.dskAuto(key), "\(name) Auto")
            add(.dskTie(key), "\(name) Tie On/Off")
            add(.dskInvert(key), "\(name) Invert Key On/Off")
            addSteps("\(name) Duration", up: "Longer (1 frame)", down: "Shorter (1 frame)") { .dskRateStep(key, $0) }
            section(.downstreamKeys, "\(name) Fill Source")
            for source in profile.keySources { add(.dskFill(key, source.id), "\(name) Fill: \(source.name)") }
            section(.downstreamKeys, "\(name) Key Source")
            for source in profile.keySources { add(.dskCut(key, source.id), "\(name) Key: \(source.name)") }
        }
    }

    private mutating func addAudio() {
        section(.audio, "Program Audio")
        addSteps("Program Audio", up: "Up 1 dB", down: "Down 1 dB") { .masterGainStep($0) }
        add(.masterEqualizer, "Program Equalizer On/Off")
        add(.masterCompressor, "Program Compressor On/Off")
        add(.masterLimiter, "Program Limiter On/Off")
        add(.masterFollowFade, "Program Audio Follows Fade to Black On/Off")
        add(.audioCrossfade, "Audio Follow Video Crossfade On/Off")
        add(.resetPeaks, "Reset Peak Meters")
        for channel in profile.audioChannels {
            section(.audio, channel.name)
            add(.audioMute(channel.id), "\(channel.name) Mute/Unmute")
            for mix in AudioMix.allCases where mix != .followVideo || channel.supportsFollowVideo {
                add(.audioMix(channel.id, mix), "\(channel.name) Audio \(mix.title)")
            }
            addSteps(channel.name, up: "Up 1 dB", down: "Down 1 dB") { .audioGainStep(channel.id, $0) }
            add(.audioEqualizer(channel.id), "\(channel.name) Equalizer On/Off")
            add(.audioCompressor(channel.id), "\(channel.name) Compressor On/Off")
            add(.audioLimiter(channel.id), "\(channel.name) Limiter On/Off")
            add(.audioExpander(channel.id), "\(channel.name) Expander/Gate On/Off")
        }
    }

    private mutating func addMedia() {
        for player in 0..<profile.mediaPlayerCount {
            let name = profile.mediaPlayerCount == 1 ? "Media Player" : "Media Player \(player + 1)"
            section(.media, name)
            addSteps("\(name):", up: "Next Still", down: "Previous Still") { .stillStep(player, $0) }
            for (still, label) in profile.stillNames.enumerated() {
                add(.still(player, still), "\(name): Still \(still + 1)\(label.isEmpty ? "" : " (\(label))")")
            }
        }
        if !profile.stillNames.isEmpty {
            section(.media, "Capture")
            add(.captureStill, "Capture Still from Program")
        }
        for generator in 0..<profile.colorCount {
            section(.media, "Color \(generator + 1)")
            for preset in ColorPreset.allCases { add(.color(generator, preset), "Color \(generator + 1): \(preset.rawValue.capitalized)") }
        }
    }

    private mutating func addMacros() {
        guard !profile.macroNames.isEmpty else { return }
        section(.macros, "Playback")
        add(.macroStop, "Stop Macro")
        add(.macroContinue, "Continue Macro")
        add(.macroLoop, "Loop Macros On/Off")
        section(.macros, "Recording")
        add(.macroRecord, "Record New Macro (first empty slot)")
        add(.macroStopRecording, "Stop Recording Macro")
        add(.macroUserWait, "Add Wait for User")
        section(.macros, "Run Macro")
        for (macro, name) in profile.macroNames.enumerated() {
            add(.macroRun(macro), "Run Macro \(macro + 1)\(name.isEmpty ? "" : " (\(name))")")
        }
    }

    private mutating func addStreaming() {
        if profile.canStream {
            section(.streaming, "Stream")
            addSwitch("Stream", on: "Start", off: "Stop") { .stream($0) }
        }
        if profile.canRecord {
            section(.streaming, "Record")
            addSwitch("Record", on: "Start", off: "Stop") { .record($0) }
            add(.recordSwitchDisk, "Switch Recording Disk")
            add(.recordInCameras, "Record in All Cameras On/Off")
        }
    }

    private mutating func addOutputs() {
        for output in 0..<profile.outputCount {
            let name = profile.outputCount == 1 ? "HDMI Out" : "Output \(output + 1)"
            section(.outputs, name)
            for source in profile.outputSources { add(.output(output, source.id), "\(name): \(source.name)") }
        }
        section(.outputs, "MultiView")
        add(.multiviewSwap, "Swap Program and Preview in MultiView")
        if profile.hasSafeArea { add(.multiviewSafeArea, "MultiView Safe Area On/Off") }
        for window in profile.meterWindows { add(.multiviewMeter(window.index), "MultiView Audio Meter: \(window.name) On/Off") }
    }

    private mutating func addCameras() {
        for camera in profile.cameras {
            let name = profile.sources.first { $0.id == camera }?.name ?? "Camera \(camera)"
            section(.cameras, name)
            add(.cameraAutoFocus(camera), "\(name) Auto Focus")
            addSteps("\(name) Focus", up: "Farther", down: "Nearer") { .cameraFocusStep(camera, $0) }
            add(.cameraAutoIris(camera), "\(name) Auto Iris")
            addSteps("\(name) Iris", up: "Close", down: "Open") { .cameraIrisStep(camera, $0) }
            addSteps("\(name) Gain") { .cameraGainStep(camera, $0) }
            add(.cameraAutoWhiteBalance(camera), "\(name) Auto White Balance")
            addSteps("\(name) White Balance", up: "Warmer", down: "Cooler") { .cameraTemperatureStep(camera, $0) }
            addSteps("\(name) Shutter", up: "Faster", down: "Slower") { .cameraShutterStep(camera, $0) }
            add(.cameraColorBars(camera), "\(name) Color Bars On/Off")
            add(.cameraRecord(camera, true), "\(name) Start Recording")
            add(.cameraRecord(camera, false), "\(name) Stop Recording")
        }
    }

    private mutating func addSettings() {
        section(.settings, "Startup State")
        add(.saveStartupState, "Save Startup State")
        add(.clearStartupState, "Clear Startup State")
        section(.settings, "Video Standard (interrupts all outputs)")
        for mode in profile.videoModes { add(.videoMode(mode), "Video Standard \(VideoStandard.name(mode))") }
    }
}
