import SwiftUI

struct MediaPanel: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let state = model.state
        VStack(spacing: 12) {
            ForEach(0..<state.mediaPlayers.count, id: \.self) { player in
                Panel(title: state.mediaPlayers.count == 1 ? "Media Player" : "Media Player \(player + 1)") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 6)], spacing: 6) {
                        ForEach(state.stills.indices, id: \.self) { still in
                            let slot = state.stills[still]
                            ActionButton(slot.isUsed && !slot.name.isEmpty ? slot.name : slot.isUsed ? "Still \(still + 1)" : "\(still + 1) (empty)",
                                         .still(player, still), isLit: state.mediaPlayers[player] == still, height: 48)
                                .opacity(slot.isUsed ? 1 : 0.55)
                        }
                    }
                    HStack(spacing: 6) {
                        ActionButton("Previous Still", .stillStep(player, -1), height: 30)
                        ActionButton("Next Still", .stillStep(player, 1), height: 30)
                        ActionButton("Capture Still from Program", .captureStill, height: 30)
                    }
                }
            }
            ForEach(0..<state.colorCount, id: \.self) { generator in
                Panel(title: "Color \(generator + 1)") {
                    HStack(spacing: 6) {
                        ForEach(ColorPreset.allCases, id: \.self) { preset in
                            ActionButton(preset.rawValue.capitalized, .color(generator, preset), height: 30)
                        }
                    }
                }
            }
        }
    }
}

struct MacrosPanel: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let state = model.state
        let used = state.macros.indices.filter { state.macros[$0].isUsed }
        VStack(spacing: 12) {
            Panel(title: "Macros") {
                if used.isEmpty {
                    Text("This ATEM has no macros yet. Record one here, or make them in ATEM Software Control.")
                        .foregroundStyle(.secondary)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: 6)], spacing: 6) {
                        ForEach(used, id: \.self) { macro in
                            ActionButton(state.macros[macro].name.isEmpty ? "Macro \(macro + 1)" : state.macros[macro].name, .macroRun(macro),
                                         isLit: state.macroStatus.isRunning && state.macroStatus.index == macro, tint: .preview, height: 48)
                        }
                    }
                }
            }
            HStack(alignment: .top, spacing: 12) {
                Panel(title: "Playback") {
                    HStack(spacing: 6) {
                        ActionButton("Stop", .macroStop, height: 30)
                        ActionButton("Continue", .macroContinue, isLit: state.macroStatus.isWaiting, height: 30)
                        ActionButton("Loop", .macroLoop, isLit: state.macroStatus.isLooping, height: 30)
                    }
                }
                Panel(title: state.macroStatus.recordingIndex.map { "Recording Macro \($0 + 1)" } ?? "Recording") {
                    HStack(spacing: 6) {
                        ActionButton("Record New", .macroRecord, isLit: state.macroStatus.recordingIndex != nil, tint: .program, height: 30)
                        ActionButton("Add Wait", .macroUserWait, height: 30)
                        ActionButton("Stop Recording", .macroStopRecording, height: 30)
                    }
                }
            }
        }
    }
}

struct OutputPanel: View {
    @Environment(AppModel.self) private var model
    @State private var pendingMode: Int?
    @State private var isClearingStartup = false

    var body: some View {
        let state = model.state
        VStack(spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                if state.supportsStreaming {
                    Panel(title: "Stream") {
                        ActionButton(state.stream.isActive ? "Stop Streaming" : "Start Streaming", .stream(.toggle), isLit: state.stream.isActive, tint: .program, height: 52)
                        LabeledContent("Service", value: state.stream.service.isEmpty ? "Not set" : state.stream.service)
                        LabeledContent("Status", value: streamStatus)
                    }
                }
                if state.supportsRecording {
                    Panel(title: "Record") {
                        HStack(spacing: 6) {
                            ActionButton(state.recording.isActive ? "Stop Recording" : "Start Recording", .record(.toggle), isLit: state.recording.isActive, tint: .program, height: 52)
                            ActionButton("Switch Disk", .recordSwitchDisk, height: 52)
                            ActionButton("Record in Cameras", .recordInCameras, isLit: state.recording.recordsInCameras, height: 52)
                        }
                        LabeledContent("Status", value: recordStatus)
                        LabeledContent("Time left on disk", value: timeLeft)
                    }
                }
            }
            ForEach(0..<state.outputs.count, id: \.self) { output in
                Panel(title: state.outputs.count == 1 ? "HDMI Out" : "Output \(output + 1)") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 6)], spacing: 6) {
                        ForEach(model.profile.outputSources) { source in
                            ActionButton(source.name, .output(output, source.id), isLit: state.outputs[output] == source.id, height: 48)
                        }
                    }
                }
            }
            Panel(title: "MultiView") {
                HStack(spacing: 6) {
                    ActionButton("Swap Program and Preview", .multiviewSwap, isLit: state.multiview.isSwapped, height: 30)
                    if model.profile.hasSafeArea {
                        ActionButton("Safe Area", .multiviewSafeArea, isLit: state.multiview.windows.values.contains { $0.showsSafeArea }, height: 30)
                    }
                }
                if !model.profile.meterWindows.isEmpty {
                    Text("Audio meters").font(.callout).foregroundStyle(.secondary)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 6)], spacing: 6) {
                        ForEach(model.profile.meterWindows, id: \.index) { window in
                            ActionButton(window.name, .multiviewMeter(window.index), isLit: state.multiview.windows[window.index]?.showsMeter ?? false, height: 30)
                        }
                    }
                }
            }
            Panel(title: "ATEM Settings") {
                HStack(spacing: 12) {
                    Picker("Video standard", selection: Binding(get: { state.videoMode }, set: { if $0 != state.videoMode { pendingMode = $0 } })) {
                        ForEach(state.videoModes, id: \.self) { Text(VideoStandard.name($0)).tag($0) }
                    }
                    .fixedSize()
                    Spacer()
                    ActionButton("Save Startup State", .saveStartupState, height: 30).frame(width: 150)
                    Button("Clear Startup State…") { isClearingStartup = true }
                }
            }
        }
        .confirmationDialog("Change the video standard?", isPresented: Binding(get: { pendingMode != nil }, set: { if !$0 { pendingMode = nil } }), presenting: pendingMode) { mode in
            Button("Change to \(VideoStandard.name(mode))") { model.perform(.videoMode(mode)) }
        } message: { _ in
            Text("Every output, including a stream or recording, is interrupted while the ATEM changes over.")
        }
        .confirmationDialog("Clear the startup state?", isPresented: $isClearingStartup) {
            Button("Clear Startup State", role: .destructive) { model.perform(.clearStartupState) }
        } message: {
            Text("The ATEM will start with its factory settings the next time it is switched on.")
        }
    }

    private var streamStatus: String {
        let stream = model.state.stream
        switch stream.status {
        case .idle: return stream.hasError ? "Stopped by an error" : "Off"
        case .connecting: return "Connecting"
        case .stopping: return "Stopping"
        case .live: return "On air \(stream.duration)" + (stream.bitrate > 0 ? ", \((Double(stream.bitrate) / 1_000_000).formatted(.number.precision(.fractionLength(1)))) Mb/s" : "")
        }
    }

    private var recordStatus: String {
        let recording = model.state.recording
        let status = switch recording.status {
        case .idle: "Off"
        case .recording: "Recording \(recording.duration)"
        case .stopping: "Stopping"
        }
        return recording.problem.map { "\(status) (\($0.lowercased()))" } ?? status
    }

    private var timeLeft: String {
        guard let seconds = model.state.recording.secondsAvailable, seconds > 0 else { return "Unknown" }
        return Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes], width: .wide))
    }
}

struct CamerasPanel: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Works with Blackmagic cameras that take control from the ATEM over HDMI.")
                .foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 340), spacing: 12)], spacing: 12) {
                ForEach(model.profile.cameras, id: \.self) { camera in
                    CameraPanel(camera: camera, values: model.state.camera(camera), name: model.state.source(camera).name)
                }
            }
        }
    }
}

private struct CameraPanel: View {
    let camera: Int
    let values: CameraState
    let name: String

    var body: some View {
        Panel(title: name) {
            HStack(spacing: 6) {
                ActionButton("Auto Focus", .cameraAutoFocus(camera), height: 30)
                ActionButton("Auto Iris", .cameraAutoIris(camera), height: 30)
                ActionButton("Auto White Balance", .cameraAutoWhiteBalance(camera), height: 30)
            }
            stepper("Focus", values.focus.map { $0.formatted(.percent.precision(.fractionLength(0))) }, "Nearer", "Farther") { .cameraFocusStep(camera, $0) }
            stepper("Iris", values.iris.map { $0.formatted(.percent.precision(.fractionLength(0))) }, "Open", "Close") { .cameraIrisStep(camera, $0) }
            stepper("Gain", values.gain.map { "\($0) dB" }, "Down", "Up") { .cameraGainStep(camera, $0) }
            stepper("White balance", values.temperature.map { "\($0) K" }, "Cooler", "Warmer") { .cameraTemperatureStep(camera, $0) }
            stepper("Shutter", values.shutterMicroseconds.flatMap { $0 > 0 ? "1/\(Int((1_000_000 / Double($0)).rounded()))" : nil }, "Slower", "Faster") { .cameraShutterStep(camera, $0) }
            HStack(spacing: 6) {
                ActionButton("Color Bars", .cameraColorBars(camera), isLit: values.showsColorBars, height: 30)
                ActionButton("Start Recording", .cameraRecord(camera, true), height: 30)
                ActionButton("Stop Recording", .cameraRecord(camera, false), height: 30)
            }
        }
    }

    private func stepper(_ title: String, _ value: String?, _ down: String, _ up: String, _ action: (Int) -> ActionKind) -> some View {
        HStack(spacing: 6) {
            Text(title)
            Spacer()
            Text(value ?? "Not reported").foregroundStyle(.secondary).monospacedDigit()
            ActionButton(down, action(-1), height: 26).frame(width: 62)
            ActionButton(up, action(1), height: 26).frame(width: 62)
        }
    }
}
