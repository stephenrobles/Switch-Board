import SwiftUI

/// The MultiView: live from a capture device when there is one, drawn from the ATEM's state when
/// not. Either way its windows can be clicked to switch.
struct MultiviewScreen: View {
    @Environment(AppModel.self) private var model
    @AppStorage("hidesVideoHint") private var hidesVideoHint = false

    var body: some View {
        let capture = model.capture
        GeometryReader { geometry in
            let picture = MultiviewLayout.fittedRect(aspectRatio: isLive ? capture.aspectRatio : 16 / 9, in: geometry.size)
            ZStack {
                Color.black
                if isLive { livePicture }
                MultiviewTiles(isLive: isLive)
                    .frame(width: picture.width, height: picture.height)
                    .position(x: picture.midX, y: picture.midY)
            }
        }
        .overlay(alignment: .top) { notice.padding(12) }
        .ignoresSafeArea(edges: [.horizontal, .bottom])
        .frame(minWidth: 320, minHeight: 180)
        .background(.black)
        .background(WindowConfigurator { window in
            window.level = model.preferences.keepsMultiviewOnTop ? .floating : .normal
        })
        .windowFullScreenBehavior(.enabled)
        .toolbar { toolbar }
        .windowToolbarFullScreenVisibility(.onHover)
        .navigationTitle("MultiView")
        .onAppear { capture.windowOpened() }
        .onDisappear { capture.windowClosed() }
    }

    private var isLive: Bool {
        #if DEBUG
        if TestPicture.isEnabled { return true }
        #endif
        return model.capture.status == .running
    }

    @ViewBuilder private var livePicture: some View {
        #if DEBUG
        if TestPicture.isEnabled { TestPicture() } else { VideoPreview(session: model.capture.session) }
        #else
        VideoPreview(session: model.capture.session)
        #endif
    }

    // MARK: - Messages over the picture

    @ViewBuilder private var notice: some View {
        let capture = model.capture
        switch capture.status {
        case .starting:
            Notice("Starting \(capture.selectedSource?.name ?? "video")…")
        case .denied:
            Notice("macOS is blocking video from your capture device.") {
                Link("Open Camera Settings", destination: URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera")!)
            }
        case .failed(let message):
            Notice(message) { Button("Try Again") { capture.restart() } }
        case .running where capture.selectedSource?.isAtemWebcam == true:
            Notice("The ATEM’s USB webcam shows Program only. For the MultiView, connect HDMI OUT to a capture device.")
        case .off where !isLive && capture.sources.isEmpty && !hidesVideoHint && !model.isDemo:
            Notice("To see live pictures here, connect the ATEM’s HDMI OUT to a capture device on this Mac.") {
                Button("Hide") { hidesVideoHint = true }
            }
        case .running, .off:
            if isLive, model.isReady, let output = model.state.outputs.first, output != SourceID.multiView {
                Notice("The ATEM’s HDMI output is showing \(model.state.source(output).name).") {
                    Button("Show MultiView") { model.perform(.output(0, SourceID.multiView)) }
                }
            }
        }
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button("Cut") { model.perform(.cut) }.help("Cut")
            Button("Auto") { model.perform(.auto) }.help("Auto")
        }
        ToolbarItemGroup(placement: .primaryAction) {
            sourceMenu
            Toggle("Keep on Top", systemImage: "pin", isOn: Bindable(model.preferences).keepsMultiviewOnTop)
                .help("Keep this window above other apps")
            Button("Full Screen", systemImage: "arrow.up.left.and.arrow.down.right") {
                WindowID.window(WindowID.multiview)?.toggleFullScreen(nil)
            }
            .help("Enter or leave full screen")
        }
    }

    private var sourceMenu: some View {
        let capture = model.capture
        return Menu {
            Picker("Picture", selection: Binding(get: { capture.selectedID }, set: { capture.select($0) })) {
                Text("Drawn (no video)").tag(String?.none)
                ForEach(capture.sources) { source in
                    Text(source.isAtemWebcam ? "\(source.name) (ATEM USB, Program only)" : source.name).tag(Optional(source.id))
                }
            }
            .pickerStyle(.inline)
            if capture.sources.isEmpty {
                Divider()
                Text("For live video, connect the ATEM’s HDMI OUT")
                Text("to a capture device plugged into this Mac.")
            }
        } label: {
            Label("Video Source", systemImage: "video")
        }
        .help("Choose where the MultiView picture comes from")
    }
}

/// A line of text over the picture, with an optional button.
private struct Notice<Accessory: View>: View {
    let text: String
    let accessory: Accessory

    init(_ text: String, @ViewBuilder accessory: () -> Accessory = { EmptyView() }) {
        self.text = text
        self.accessory = accessory()
    }

    var body: some View {
        HStack(spacing: 12) {
            Text(text)
            accessory
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.regularMaterial, in: Capsule())
    }
}

/// The windows of the MultiView, laid over the live picture or drawn in place of it.
private struct MultiviewTiles: View {
    let isLive: Bool
    @Environment(AppModel.self) private var model

    var body: some View {
        let state = model.state
        let layout = MultiviewLayout(smallQuadrants: state.multiview.smallQuadrants, isSwapped: state.multiview.isSwapped)
        GeometryReader { geometry in
            ForEach(layout.tiles) { tile in
                let size = CGSize(width: tile.frame.width * geometry.size.width, height: tile.frame.height * geometry.size.height)
                MultiviewTile(tile: tile, source: state.multiview.windows[tile.id]?.source, isLive: isLive, scale: geometry.size.width / 1120)
                    .frame(width: size.width, height: size.height)
                    .position(x: tile.frame.midX * geometry.size.width, y: tile.frame.midY * geometry.size.height)
            }
        }
        .disabled(!model.isReady)
        .opacity(model.isReady || isLive ? 1 : 0.4)
        .overlay {
            if !model.isReady, !isLive {
                Text(model.target == nil ? "Not connected to an ATEM" : "Connecting…").font(.title2).foregroundStyle(.white)
            }
        }
    }
}

private struct MultiviewTile: View {
    let tile: MultiviewLayout.Tile
    /// Nil for the status windows along the bottom, which the ATEM doesn't report.
    let source: Int?
    let isLive: Bool
    let scale: CGFloat

    @Environment(AppModel.self) private var model
    @State private var isHovered = false

    var body: some View {
        let info = source.map(model.state.source)
        let isSwitchable = info?.isSwitchable ?? false
        ZStack {
            if !isLive { drawn(info) }
            if isSwitchable, isHovered {
                Rectangle().strokeBorder(.white.opacity(0.8), lineWidth: 2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .onTapGesture { if let info, isSwitchable { click(info.id) } }
        .help(isSwitchable ? help(info?.name ?? "") : "")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(info?.name ?? "Status")
        .accessibilityAddTraits(isSwitchable ? .isButton : [])
    }

    private func help(_ name: String) -> String {
        switch model.preferences.tileClick {
        case .previewThenProgram: "\(name): click for Preview, double-click for Program"
        case .program: "\(name): click for Program"
        }
    }

    /// The first click of a double-click acts at once: waiting to see if there is a second would make switching feel slow.
    private func click(_ source: Int) {
        switch model.preferences.tileClick {
        case .program: model.perform(.program(source))
        case .previewThenProgram: model.perform((NSApp.currentEvent?.clickCount ?? 1) >= 2 ? .program(source) : .preview(source))
        }
    }

    // MARK: - Drawn picture

    @ViewBuilder private func drawn(_ info: SourceInfo?) -> some View {
        let state = model.state
        // The two big windows show whatever Program and Preview are showing.
        let shown = switch source {
        case SourceID.program: state.source(state.program)
        case SourceID.preview: state.source(state.preview)
        default: info
        }
        let tally: Color? = switch source {
        case SourceID.program: .program
        case SourceID.preview: .preview
        case let source? where state.liveSources.contains(source): .program
        case state.preview: .preview
        default: nil
        }
        Rectangle()
            .fill(tile.isLarge ? Color(white: 0.13) : Color(white: 0.1))
            .overlay {
                if model.isDemo, let shown {
                    if source == SourceID.program { DemoProgram() } else { DemoPicture(source: shown.id) }
                } else if let shown {
                    Text(shown.name)
                        .font(.system(size: (tile.isLarge ? 34 : 18) * scale, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .padding(8 * scale)
                } else {
                    status
                }
            }
            .overlay(alignment: .bottom) {
                if let info, tile.isLarge || model.isDemo {
                    Text(source == SourceID.program && state.fadeToBlack.isBlack ? "\(info.name) (faded to black)" : info.name)
                        .font(.system(size: 13 * scale, weight: .medium))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8 * scale)
                        .padding(.vertical, 3 * scale)
                        .background((tally ?? .gray).opacity(0.85), in: RoundedRectangle(cornerRadius: 3 * scale))
                        .padding(.bottom, 10 * scale)
                }
            }
            .overlay { Rectangle().strokeBorder(tally ?? Color(white: 0.28), lineWidth: tally == nil ? 1 : max(2, 4 * scale)) }
    }

    /// The last three windows on the Mini range: streaming, recording, audio.
    @ViewBuilder private var status: some View {
        let state = model.state
        switch tile.id {
        case 7 where state.supportsStreaming: statusText("Stream", state.stream.isActive ? "On air \(state.stream.duration)" : "Off", state.stream.isActive)
        case 9: AudioStatus(scale: scale)
        case 8 where state.supportsRecording: statusText("Record", state.recording.isActive ? state.recording.duration : state.recording.problem ?? "Off", state.recording.isActive)
        default: EmptyView()
        }
    }

    private func statusText(_ title: String, _ value: String, _ isActive: Bool) -> some View {
        VStack(spacing: 4 * scale) {
            Text(title).font(.system(size: 12 * scale)).foregroundStyle(.secondary)
            Text(value).font(.system(size: 18 * scale, weight: .semibold)).monospacedDigit()
                .foregroundStyle(isActive ? Color.program : .white)
        }
    }
}

/// The audio window of a drawn MultiView: the program level.
private struct AudioStatus: View {
    let scale: CGFloat
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 8 * scale) {
            Text("Program audio").font(.system(size: 12 * scale)).foregroundStyle(.secondary)
            LevelMeter(level: model.meters.master).frame(height: 14 * scale)
        }
        .padding(.horizontal, 24 * scale)
        .onAppear { model.beginMetering() }
        .onDisappear { model.endMetering() }
    }
}

/// Reaches the NSWindow for the few things SwiftUI has no setting for.
private struct WindowConfigurator: NSViewRepresentable {
    let configure: (NSWindow) -> Void

    func makeNSView(context: Context) -> NSView { Finder(configure: configure) }

    func updateNSView(_ view: NSView, context: Context) {
        if let window = view.window { configure(window) }
    }

    private final class Finder: NSView {
        let configure: (NSWindow) -> Void

        init(configure: @escaping (NSWindow) -> Void) {
            self.configure = configure
            super.init(frame: .zero)
        }

        @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window { configure(window) }
        }
    }
}

#if DEBUG
/// Stands in for a capture device: the standard 16:9 MultiView arrangement with numbered windows,
/// for checking that clicks land on the right window at any size. Launch with `-testPicture YES`.
private struct TestPicture: View {
    static let isEnabled = UserDefaults.standard.bool(forKey: "testPicture")

    var body: some View {
        Canvas { context, size in
            let picture = MultiviewLayout.fittedRect(aspectRatio: 16 / 9, in: size)
            context.fill(Path(picture), with: .color(Color(red: 0.1, green: 0.14, blue: 0.2)))
            var boxes = [CGRect(x: 0, y: 0, width: 960, height: 540), CGRect(x: 960, y: 0, width: 960, height: 540)]
            for row in 0..<2 { for column in 0..<4 { boxes.append(CGRect(x: column * 480, y: 540 + row * 270, width: 480, height: 270)) } }
            for (index, box) in boxes.enumerated() {
                let scale = picture.width / 1920
                let frame = CGRect(x: picture.minX + box.minX * scale, y: picture.minY + box.minY * scale, width: box.width * scale, height: box.height * scale)
                context.stroke(Path(frame), with: .color(.gray), lineWidth: 1)
                context.draw(Text("Window \(index)").font(.system(size: 40 * scale)).foregroundStyle(.white), at: CGPoint(x: frame.midX, y: frame.midY))
            }
        }
    }
}
#endif
