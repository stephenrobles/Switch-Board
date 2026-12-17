import AppKit
import Network
import Observation

/// The connection to one ATEM and everything the windows share.
@Observable
final class AppModel {
    enum Connection: Equatable {
        case disconnected, connecting, connected, reconnecting, refused
    }

    private(set) var connection = Connection.disconnected
    private(set) var target: SwitcherTarget?
    private(set) var address: String?
    private(set) var state = SwitcherState()
    /// What the status bar says: the last thing sent, or why nothing was.
    private(set) var lastAction: LastAction?

    private(set) var profile: SwitcherProfile
    private(set) var catalog: ActionCatalog

    let preferences = Preferences()
    let discovery = AtemDiscovery()
    let meters = AudioMeters()
    let capture = CaptureManager()
    @ObservationIgnored private(set) var shortcuts: ShortcutCenter!

    struct LastAction: Equatable {
        var title: String
        var isProblem = false
        let date = Date()
    }

    /// Set by `AppCommands`, so shortcuts can open windows too.
    @ObservationIgnored var openWindow: ((String) -> Void)?

    @ObservationIgnored private var socket: SwitcherLink?
    /// Goes up with every connect, so late events from an earlier connection are ignored.
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var activity: NSObjectProtocol?
    @ObservationIgnored private var clock: Timer?
    @ObservationIgnored private var meterViewers = 0
    @ObservationIgnored private var paced: [String: PacedSend] = [:]
    @ObservationIgnored private var connectStart = Date.distantPast
    /// Goes up with every change the ATEM reports, so a script can wait for the result of its action.
    @ObservationIgnored private var changeCount = 0

    var isReady: Bool { connection == .connected && state.isReady }
    var isDemo: Bool { target == .demo }

    /// Why the ATEM can't be used yet, or nil when it can.
    var connectionNote: String? {
        switch connection {
        case .disconnected: "Not connected"
        case .connecting, .refused: "Connecting…"
        case .reconnecting: "Reconnecting…"
        case .connected: state.isReady ? nil : "Connecting…"
        }
    }

    init() {
        let profile = preferences.profile ?? .atemMiniPro
        self.profile = profile
        catalog = ActionCatalog(profile: profile)
        shortcuts = ShortcutCenter(
            store: ShortcutStore(),
            titleOf: { [weak self] in self?.catalog[$0]?.title },
            run: { [weak self] in self?.run(actionID: $0, isRepeat: $1) ?? false }
        )
    }

    func start() {
        shortcuts.start()
        discovery.start()
        if preferences.reconnectsAtLaunch, let last = preferences.lastTarget { connect(to: last) }
    }

    // MARK: - Connection

    func connect(to target: SwitcherTarget) {
        socket?.stop()
        generation += 1
        let generation = generation
        self.target = target
        address = nil
        state = SwitcherState()
        connection = .connecting
        connectStart = Date()
        lastAction = nil
        // The demo is for a look around, so the real ATEM and its names are what's remembered.
        if target != .demo { preferences.lastTarget = target }

        let onEvent: @Sendable (AtemSocket.Event) -> Void = { [weak self] event in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self, self.generation == generation else { return }
                    self.handle(event)
                }
            }
        }
        let socket: SwitcherLink = if let endpoint = target.endpoint {
            AtemSocket(endpoint: endpoint, onEvent: onEvent)
        } else {
            DemoSwitcher(onEvent: onEvent)
        }
        self.socket = socket
        socket.start()
        if activity == nil {
            // App Nap would slow the timers that keep the connection alive.
            activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Connected to an ATEM")
        }
    }

    func disconnect() {
        generation += 1
        socket?.stop()
        socket = nil
        if isDemo { use(preferences.profile ?? .atemMiniPro) } else { preferences.lastTarget = nil }
        target = nil
        address = nil
        connection = .disconnected
        stopClock()
        meters.reset()
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
    }

    private func handle(_ event: AtemSocket.Event) {
        switch event {
        case .connecting:
            if connection == .refused { connection = .connecting }
        case .established(let address):
            state = SwitcherState()
            self.address = address
            connection = .connected
            if meterViewers > 0 { socket?.send([ActionKind.sendAudioLevels(true)]) }
            startClock()
        case .commands(let commands):
            let changed = state.apply(commands)
            meters.apply(commands)
            if commands.contains(where: { !Self.routineMessages.contains($0.name) }) { changeCount += 1 }
            if changed, state.isReady { updateProfile() }
        case .lost:
            connection = .reconnecting
            stopClock()
            meters.reset()
        case .refused:
            connection = .refused
        }
    }

    private func updateProfile() {
        let new = state.profile
        guard new != profile else { return }
        use(new)
        if !isDemo { preferences.profile = new }
    }

    private func use(_ new: SwitcherProfile) {
        profile = new
        catalog = ActionCatalog(profile: new)
    }

    /// The ATEM only reports how long it has been streaming or recording when asked.
    private func startClock() {
        stopClock()
        clock = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if self.state.stream.isActive { self.socket?.send([ActionKind.requestStreamDuration]) }
                if self.state.recording.isActive { self.socket?.send([ActionKind.requestRecordDuration]) }
            }
        }
    }

    private func stopClock() {
        clock?.invalidate()
        clock = nil
    }

    // MARK: - Actions

    /// Returns true when something was sent to the ATEM.
    @discardableResult
    func perform(_ action: ActionKind) -> Bool {
        if case .app(let action) = action {
            perform(action)
            return false
        }
        let title = catalog[action.id]?.title ?? "That action"
        guard isReady else {
            lastAction = LastAction(title: "Not connected: \(title) was not sent", isProblem: true)
            return false
        }
        let commands = action.commands(for: state)
        socket?.send(commands)
        lastAction = commands.isEmpty
            ? LastAction(title: "\(title): nothing to change")
            : LastAction(title: title)
        return !commands.isEmpty
    }

    /// Runs an action from its shortcut. Returns false when the ATEM has no such action.
    private func run(actionID: String, isRepeat: Bool) -> Bool {
        guard let item = catalog[actionID] else { return false }
        if !isRepeat || item.kind.repeatsWhileHeld { perform(item.kind) }
        return true
    }

    private func perform(_ action: AppAction) {
        switch action {
        case .showControls:
            show(WindowID.controls)
        case .showMultiView:
            if let window = WindowID.window(WindowID.multiview), window.isVisible {
                window.close()
            } else {
                show(WindowID.multiview)
            }
        case .multiViewFullScreen:
            if let window = WindowID.window(WindowID.multiview), window.isVisible {
                window.toggleFullScreen(nil)
            } else {
                show(WindowID.multiview)
                // The window exists only after SwiftUI has made it.
                DispatchQueue.main.async { WindowID.window(WindowID.multiview)?.toggleFullScreen(nil) }
            }
        case .multiViewOnTop:
            preferences.keepsMultiviewOnTop.toggle()
        }
    }

    /// Opens a window in front of every app, ready for its keys: a shortcut or the menu bar icon can
    /// ask for one while another app is in use.
    func show(_ window: String) {
        NSApp.activate()
        openWindow?(window)
    }

    // MARK: - Scripts

    /// What the ATEM sends without anything having been switched: levels, the time, and the length
    /// and speed of a stream or recording.
    private static let routineMessages: Set = ["FMLv", "FDLv", "Time", "SRST", "SRSS", "RTMR"]

    /// Runs an action for a script. Many actions start from what the ATEM last reported (On/Off, Up,
    /// Down), so this returns only once it has answered, and the next line of the script can count on it.
    func runFromScript(_ name: String) async throws(ScriptProblem) {
        // A script can be what opened Switch Board, so give it a moment to connect. The names are
        // the connected ATEM's own, so look the action up after that.
        if catalog.item(named: name)?.category != .app {
            await wait(until: connectStart + 5) { connection != .connecting && (connection != .connected || isReady) }
        }
        guard let item = catalog.item(named: name) else { throw .unknownAction(name) }
        let before = changeCount
        guard perform(item.kind) else {
            if item.category != .app, !isReady { throw .notConnected(title: item.title) }
            return
        }
        // An action that changes nothing, such as previewing what is already there, may get no answer.
        await wait(until: Date() + 0.25) { changeCount != before }
    }

    private func wait(until deadline: Date, for condition: () -> Bool) async {
        while !condition(), Date() < deadline { try? await Task.sleep(for: .milliseconds(5)) }
    }

    // MARK: - Sliders

    func setTransitionPosition(_ fraction: Double) {
        sendPaced("position", ActionKind.transitionPosition(Int(fraction * 10000)))
    }

    func setGain(_ gain: Int, for channel: AudioChannelID) {
        sendPaced("gain.\(channel.input).\(channel.source)", ActionKind.audioGain(channel, gain))
    }

    func setMasterGain(_ gain: Int) {
        sendPaced("gain.master", ActionKind.masterGain(gain))
    }

    private struct PacedSend {
        var waiting: AtemCommand?
    }

    /// A drag makes far more changes than the ATEM needs. Sends at most 30 a second for each
    /// slider, and always the last one.
    private func sendPaced(_ key: String, _ command: AtemCommand) {
        guard isReady else { return }
        if paced[key] != nil {
            paced[key]?.waiting = command
            return
        }
        paced[key] = PacedSend()
        socket?.send([command])
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(33)) { [self] in
            let waiting = paced.removeValue(forKey: key)?.waiting
            if let waiting { sendPaced(key, waiting) }
        }
    }

    // MARK: - Audio meters

    /// Levels arrive ten or more times a second, so ask for them only while something shows them.
    func beginMetering() {
        meterViewers += 1
        if meterViewers == 1, connection == .connected { socket?.send([ActionKind.sendAudioLevels(true)]) }
    }

    func endMetering() {
        meterViewers = max(0, meterViewers - 1)
        if meterViewers == 0 {
            socket?.send([ActionKind.sendAudioLevels(false)])
            meters.reset()
        }
    }
}
