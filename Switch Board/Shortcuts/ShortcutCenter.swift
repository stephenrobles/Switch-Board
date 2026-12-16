import AppKit
import Carbon.HIToolbox
import Observation

/// Turns key presses into actions, and records new shortcuts.
@Observable
final class ShortcutCenter {
    let store: ShortcutStore

    /// The action waiting for a key to be pressed.
    private(set) var recordingActionID: String?
    /// Actions whose system-wide key another app already holds.
    private(set) var refusedHotKeys: Set<String> = []

    @ObservationIgnored private var monitor: Any?
    @ObservationIgnored private var hotKeys: HotKeyRegistry?
    @ObservationIgnored private var resignObserver: NSObjectProtocol?
    @ObservationIgnored private let titleOf: (String) -> String?
    @ObservationIgnored private let run: (_ actionID: String, _ isRepeat: Bool) -> Bool

    /// - Parameters:
    ///   - titleOf: the name of an action, or nil when the current ATEM doesn't have it.
    ///   - run: carries out an action; returns false when there is no such action.
    init(store: ShortcutStore, titleOf: @escaping (String) -> String?, run: @escaping (_ actionID: String, _ isRepeat: Bool) -> Bool) {
        self.store = store
        self.titleOf = titleOf
        self.run = run
    }

    func start() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            return self.handle(event) ? nil : event
        }
        hotKeys = HotKeyRegistry { [weak self] actionID in
            _ = self?.run(actionID, false)
        }
        resignObserver = NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.cancelRecording() }
        }
        registerHotKeys()
    }

    private func registerHotKeys() {
        // While recording, let every key through to the recorder.
        var combos: [String: KeyCombo] = [:]
        if recordingActionID == nil {
            for actionID in store.shortcuts.keys { combos[actionID] = store.comboInOtherApps(for: actionID) }
        }
        refusedHotKeys = hotKeys?.register(combos) ?? []
    }

    // MARK: - Changing shortcuts

    func beginRecording(_ actionID: String) {
        recordingActionID = actionID
        registerHotKeys()
    }

    func cancelRecording() {
        guard recordingActionID != nil else { return }
        recordingActionID = nil
        registerHotKeys()
    }

    func clear(_ actionID: String) {
        store.clear(actionID)
        registerHotKeys()
    }

    func setWorksEverywhere(_ on: Bool, for actionID: String) {
        store.setWorksEverywhere(on, for: actionID)
        registerHotKeys()
    }

    func setAddsControlOptionInOtherApps(_ on: Bool) {
        store.addsControlOptionInOtherApps = on
        registerHotKeys()
    }

    func restoreDefaults() {
        store.restoreDefaults()
        registerHotKeys()
    }

    func replaceAll(with shortcuts: [String: Shortcut]) {
        store.replaceAll(with: shortcuts)
        registerHotKeys()
    }

    // MARK: - Keys

    /// Returns true when the key has been dealt with and nothing else should see it.
    private func handle(_ event: NSEvent) -> Bool {
        if let recordingActionID {
            // After this event, because recording may have to ask a question.
            if !event.isARepeat { DispatchQueue.main.async { self.record(event, for: recordingActionID) } }
            return true
        }
        guard let window = NSApp.keyWindow, WindowID.takesShortcuts(window),
              NSApp.modalWindow == nil, window.attachedSheet == nil,
              !(window.firstResponder is NSTextView),
              let actionID = store.actionID(for: KeyCombo(event: event)) else { return false }
        return run(actionID, event.isARepeat)
    }

    private func record(_ event: NSEvent, for actionID: String) {
        guard recordingActionID == actionID else { return }
        let combo = KeyCombo(event: event)
        if combo.modifiers == 0, combo.keyCode == UInt16(kVK_Escape) {
            cancelRecording()
            return
        }
        if combo.modifiers == 0, [kVK_Delete, kVK_ForwardDelete].contains(Int(combo.keyCode)) {
            store.clear(actionID)
            cancelRecording()
            return
        }
        recordingActionID = nil
        if let item = menuItem(using: event) {
            alert("\(combo.display) is already a menu command", "“\(item.title)” uses it. Choose another key.")
        } else if let other = store.actionID(for: combo), other != actionID, let title = titleOf(other) {
            if confirmReplacing(combo, usedBy: title) { store.assign(combo, to: actionID) }
        } else {
            store.assign(combo, to: actionID)
        }
        registerHotKeys()
    }

    /// The menu command with the same keys, such as ⌘Q.
    private func menuItem(using event: NSEvent) -> NSMenuItem? {
        let flags = event.modifierFlags.intersection(KeyCombo.relevantModifiers)
        guard flags.contains(.command) || flags.contains(.control), let characters = event.charactersIgnoringModifiers?.lowercased() else { return nil }
        func search(_ menu: NSMenu) -> NSMenuItem? {
            for item in menu.items {
                if let submenu = item.submenu, let found = search(submenu) { return found }
                guard !item.keyEquivalent.isEmpty else { continue }
                var wanted = item.keyEquivalentModifierMask.intersection(KeyCombo.relevantModifiers)
                if item.keyEquivalent != item.keyEquivalent.lowercased() { wanted.insert(.shift) }
                if wanted == flags, item.keyEquivalent.lowercased() == characters { return item }
            }
            return nil
        }
        return NSApp.mainMenu.flatMap(search)
    }

    private func confirmReplacing(_ combo: KeyCombo, usedBy title: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = "\(combo.display) is already in use"
        alert.informativeText = "It runs “\(title)”. If you replace it, that action will have no shortcut."
        alert.addButton(withTitle: "Replace")
        alert.addButton(withTitle: "Cancel")
        return alert.runModal() == .alertFirstButtonReturn
    }

    private func alert(_ title: String, _ message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.runModal()
    }
}

/// The app's windows, by scene identifier.
enum WindowID {
    static let controls = "controls"
    static let multiview = "multiview"
    static let shortcuts = "shortcuts"

    /// Shortcuts without "Works in other apps" act only in the windows used for switching.
    static func takesShortcuts(_ window: NSWindow) -> Bool {
        matches(window, controls) || matches(window, multiview)
    }

    static func window(_ id: String) -> NSWindow? { NSApp.windows.first { matches($0, id) } }

    private static func matches(_ window: NSWindow, _ id: String) -> Bool {
        window.identifier?.rawValue.hasPrefix(id) ?? false
    }
}
