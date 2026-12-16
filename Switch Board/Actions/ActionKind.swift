import Foundation

nonisolated enum SwitchChange: String, Hashable, CaseIterable, Sendable {
    case toggle, on, off

    func applied(to current: Bool) -> Bool {
        switch self {
        case .toggle: !current
        case .on: true
        case .off: false
        }
    }
}

nonisolated enum ColorPreset: String, Hashable, CaseIterable, Sendable {
    case white, black, gray, red, yellow, green, cyan, blue, magenta

    /// Hue in tenths of a degree, saturation and luma in thousandths.
    var hsl: (hue: Int, saturation: Int, luma: Int) {
        switch self {
        case .white: (0, 0, 1000)
        case .black: (0, 0, 0)
        case .gray: (0, 0, 500)
        case .red: (0, 1000, 500)
        case .yellow: (600, 1000, 500)
        case .green: (1200, 1000, 500)
        case .cyan: (1800, 1000, 500)
        case .blue: (2400, 1000, 500)
        case .magenta: (3000, 1000, 500)
        }
    }
}

/// Things the app itself does, which can have shortcuts like everything else.
nonisolated enum AppAction: String, Hashable, CaseIterable, Sendable {
    case showMultiView, multiViewFullScreen, multiViewOnTop, showControls

    var title: String {
        switch self {
        case .showMultiView: "Open or Close MultiView Window"
        case .multiViewFullScreen: "MultiView Full Screen"
        case .multiViewOnTop: "Keep MultiView on Top"
        case .showControls: "Show Controls"
        }
    }
}

/// Every action that can be run from a button or a keyboard shortcut.
nonisolated enum ActionKind: Hashable, Sendable {
    // Switching
    case program(Int), preview(Int), autoTo(Int)
    case cut, auto, fadeToBlack, fadeToBlackRateStep(Int)
    // Transitions
    case transitionStyle(TransitionStyle), transitionRate(Int), transitionRateStep(Int), previewTransition
    case nextBackground, nextKey(Int)
    case dipSource(Int)
    case wipePattern(Int), wipeReverse, wipeFlipFlop
    case dveEffect(Int), dveReverse, dveFlipFlop
    // Upstream keys
    case keyOnAir(Int, SwitchChange), keyType(Int, KeyType), keyFill(Int, Int), keyCut(Int, Int)
    case keyCorner(Int, ScreenCorner), keySizeStep(Int, Int), keyBorder(Int), keyShadow(Int), keyInvert(Int)
    case keyFly(Int), keyRunTo(Int, KeyFrame), keyStore(Int, KeyFrame)
    // Downstream keys
    case dskOnAir(Int, SwitchChange), dskAuto(Int), dskTie(Int), dskFill(Int, Int), dskCut(Int, Int)
    case dskInvert(Int), dskRateStep(Int, Int)
    // Outputs and media
    case output(Int, Int)
    case still(Int, Int), stillStep(Int, Int), captureStill
    case color(Int, ColorPreset)
    // Macros
    case macroRun(Int), macroStop, macroContinue, macroLoop, macroRecord, macroStopRecording, macroUserWait
    // Streaming and recording
    case stream(SwitchChange), record(SwitchChange), recordSwitchDisk, recordInCameras
    // Audio
    case audioMix(AudioChannelID, AudioMix), audioMute(AudioChannelID), audioGainStep(AudioChannelID, Int)
    case audioEqualizer(AudioChannelID), audioCompressor(AudioChannelID), audioLimiter(AudioChannelID), audioExpander(AudioChannelID)
    case masterGainStep(Int), masterEqualizer, masterCompressor, masterLimiter, masterFollowFade, audioCrossfade, resetPeaks
    // Cameras
    case cameraAutoFocus(Int), cameraFocusStep(Int, Int), cameraAutoIris(Int), cameraIrisStep(Int, Int)
    case cameraGainStep(Int, Int), cameraAutoWhiteBalance(Int), cameraTemperatureStep(Int, Int)
    case cameraShutterStep(Int, Int), cameraColorBars(Int), cameraRecord(Int, Bool)
    // MultiView and settings
    case multiviewSwap, multiviewMeter(Int), multiviewSafeArea
    case videoMode(Int), saveStartupState, clearStartupState
    // The app
    case app(AppAction)

    /// Holding the key down repeats small adjustments, and nothing else.
    var repeatsWhileHeld: Bool {
        switch self {
        case .transitionRateStep, .fadeToBlackRateStep, .keySizeStep, .dskRateStep, .stillStep, .audioGainStep,
             .masterGainStep, .cameraFocusStep, .cameraIrisStep, .cameraGainStep, .cameraTemperatureStep,
             .cameraShutterStep:
            true
        default:
            false
        }
    }

    /// Stored with the shortcut, so these must never change.
    var id: String {
        switch self {
        case .program(let source): "program.\(source)"
        case .preview(let source): "preview.\(source)"
        case .autoTo(let source): "autoTo.\(source)"
        case .cut: "cut"
        case .auto: "auto"
        case .fadeToBlack: "ftb"
        case .fadeToBlackRateStep(let step): "ftb.rate.\(step)"
        case .transitionStyle(let style): "transition.style.\(style.rawValue)"
        case .transitionRate(let tenths): "transition.seconds.\(tenths)"
        case .transitionRateStep(let step): "transition.rate.\(step)"
        case .previewTransition: "transition.preview"
        case .nextBackground: "next.background"
        case .nextKey(let key): "next.key.\(key)"
        case .dipSource(let source): "dip.source.\(source)"
        case .wipePattern(let pattern): "wipe.pattern.\(pattern)"
        case .wipeReverse: "wipe.reverse"
        case .wipeFlipFlop: "wipe.flipflop"
        case .dveEffect(let effect): "dve.effect.\(effect)"
        case .dveReverse: "dve.reverse"
        case .dveFlipFlop: "dve.flipflop"
        case .keyOnAir(let key, let change): "key.\(key).onair.\(change.rawValue)"
        case .keyType(let key, let type): "key.\(key).type.\(type.rawValue)"
        case .keyFill(let key, let source): "key.\(key).fill.\(source)"
        case .keyCut(let key, let source): "key.\(key).cut.\(source)"
        case .keyCorner(let key, let corner): "key.\(key).corner.\(corner.rawValue)"
        case .keySizeStep(let key, let step): "key.\(key).size.\(step)"
        case .keyBorder(let key): "key.\(key).border"
        case .keyShadow(let key): "key.\(key).shadow"
        case .keyInvert(let key): "key.\(key).invert"
        case .keyFly(let key): "key.\(key).fly"
        case .keyRunTo(let key, let frame): "key.\(key).runto.\(frame.rawValue)"
        case .keyStore(let key, let frame): "key.\(key).store.\(frame.rawValue)"
        case .dskOnAir(let key, let change): "dsk.\(key).onair.\(change.rawValue)"
        case .dskAuto(let key): "dsk.\(key).auto"
        case .dskTie(let key): "dsk.\(key).tie"
        case .dskFill(let key, let source): "dsk.\(key).fill.\(source)"
        case .dskCut(let key, let source): "dsk.\(key).cut.\(source)"
        case .dskInvert(let key): "dsk.\(key).invert"
        case .dskRateStep(let key, let step): "dsk.\(key).rate.\(step)"
        case .output(let output, let source): "output.\(output).\(source)"
        case .still(let player, let still): "media.\(player).still.\(still)"
        case .stillStep(let player, let step): "media.\(player).step.\(step)"
        case .captureStill: "media.capture"
        case .color(let generator, let preset): "color.\(generator).\(preset.rawValue)"
        case .macroRun(let macro): "macro.run.\(macro)"
        case .macroStop: "macro.stop"
        case .macroContinue: "macro.continue"
        case .macroLoop: "macro.loop"
        case .macroRecord: "macro.record"
        case .macroStopRecording: "macro.stoprecording"
        case .macroUserWait: "macro.userwait"
        case .stream(let change): "stream.\(change.rawValue)"
        case .record(let change): "record.\(change.rawValue)"
        case .recordSwitchDisk: "record.switchdisk"
        case .recordInCameras: "record.cameras"
        case .audioMix(let channel, let mix): "audio.\(channel.input).\(channel.source).mix.\(mix.rawValue)"
        case .audioMute(let channel): "audio.\(channel.input).\(channel.source).mute"
        case .audioGainStep(let channel, let step): "audio.\(channel.input).\(channel.source).gain.\(step)"
        case .audioEqualizer(let channel): "audio.\(channel.input).\(channel.source).eq"
        case .audioCompressor(let channel): "audio.\(channel.input).\(channel.source).compressor"
        case .audioLimiter(let channel): "audio.\(channel.input).\(channel.source).limiter"
        case .audioExpander(let channel): "audio.\(channel.input).\(channel.source).expander"
        case .masterGainStep(let step): "master.gain.\(step)"
        case .masterEqualizer: "master.eq"
        case .masterCompressor: "master.compressor"
        case .masterLimiter: "master.limiter"
        case .masterFollowFade: "master.followftb"
        case .audioCrossfade: "master.crossfade"
        case .resetPeaks: "master.resetpeaks"
        case .cameraAutoFocus(let camera): "camera.\(camera).autofocus"
        case .cameraFocusStep(let camera, let step): "camera.\(camera).focus.\(step)"
        case .cameraAutoIris(let camera): "camera.\(camera).autoiris"
        case .cameraIrisStep(let camera, let step): "camera.\(camera).iris.\(step)"
        case .cameraGainStep(let camera, let step): "camera.\(camera).gain.\(step)"
        case .cameraAutoWhiteBalance(let camera): "camera.\(camera).autowb"
        case .cameraTemperatureStep(let camera, let step): "camera.\(camera).temperature.\(step)"
        case .cameraShutterStep(let camera, let step): "camera.\(camera).shutter.\(step)"
        case .cameraColorBars(let camera): "camera.\(camera).bars"
        case .cameraRecord(let camera, let on): "camera.\(camera).record.\(on ? "start" : "stop")"
        case .multiviewSwap: "multiview.swap"
        case .multiviewMeter(let window): "multiview.meter.\(window)"
        case .multiviewSafeArea: "multiview.safearea"
        case .videoMode(let mode): "settings.videomode.\(mode)"
        case .saveStartupState: "settings.startup.save"
        case .clearStartupState: "settings.startup.clear"
        case .app(let action): "app.\(action.rawValue)"
        }
    }
}
