import AppKit
import Carbon.HIToolbox
import Foundation
import Observation

nonisolated struct Shortcut: Codable, Hashable, Sendable {
    var combo: KeyCombo
    /// Works while another app is in front.
    var worksEverywhere = false
}

/// Which key runs which action. One key per action, one action per key.
@Observable
final class ShortcutStore {
    private(set) var shortcuts: [String: Shortcut]
    /// Plain keys, which can't be taken over everywhere, work in other apps with ⌃⌥ held.
    var addsControlOptionInOtherApps: Bool {
        didSet { defaults.set(addsControlOptionInOtherApps, forKey: Self.controlOptionKey) }
    }

    @ObservationIgnored private let defaults: UserDefaults
    private static let storageKey = "shortcuts"
    private static let controlOptionKey = "addsControlOptionInOtherApps"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        addsControlOptionInOtherApps = defaults.bool(forKey: Self.controlOptionKey)
        shortcuts = defaults.data(forKey: Self.storageKey)
            .flatMap { try? JSONDecoder().decode([String: Shortcut].self, from: $0) } ?? Self.standard
    }

    /// The keys ATEM Software Control uses: numbers preview, Shift puts on program, Space cuts, Return runs Auto.
    static let standard: [String: Shortcut] = {
        var result: [String: Shortcut] = [
            ActionKind.cut.id: Shortcut(combo: KeyCombo(kVK_Space)),
            ActionKind.auto.id: Shortcut(combo: KeyCombo(kVK_Return)),
        ]
        let numbers = [kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8]
        for (index, key) in numbers.enumerated() {
            result[ActionKind.preview(index + 1).id] = Shortcut(combo: KeyCombo(key))
            result[ActionKind.program(index + 1).id] = Shortcut(combo: KeyCombo(key, .shift))
        }
        return result
    }()

    subscript(action: ActionKind) -> Shortcut? { shortcuts[action.id] }

    func actionID(for combo: KeyCombo) -> String? {
        shortcuts.first { $0.value.combo == combo }?.key
    }

    /// What to press for an action while another app is in front, or nil when nothing works there.
    func comboInOtherApps(for actionID: String) -> KeyCombo? {
        guard let shortcut = shortcuts[actionID] else { return nil }
        if shortcut.worksEverywhere { return shortcut.combo }
        guard addsControlOptionInOtherApps, !shortcut.combo.canWorkEverywhere else { return nil }
        let combo = KeyCombo(Int(shortcut.combo.keyCode), shortcut.combo.flags.union([.control, .option]))
        // Someone may have given exactly that to another action.
        return self.actionID(for: combo) == nil ? combo : nil
    }

    /// Gives a key to an action, taking it from any other action that had it.
    func assign(_ combo: KeyCombo, to actionID: String) {
        let worksEverywhere = shortcuts[actionID]?.worksEverywhere ?? false
        for (other, shortcut) in shortcuts where shortcut.combo == combo { shortcuts[other] = nil }
        shortcuts[actionID] = Shortcut(combo: combo, worksEverywhere: worksEverywhere && combo.canWorkEverywhere)
        save()
    }

    func clear(_ actionID: String) {
        shortcuts[actionID] = nil
        save()
    }

    func setWorksEverywhere(_ on: Bool, for actionID: String) {
        guard let combo = shortcuts[actionID]?.combo, !on || combo.canWorkEverywhere else { return }
        shortcuts[actionID]?.worksEverywhere = on
        save()
    }

    func restoreDefaults() {
        shortcuts = Self.standard
        save()
    }

    func replaceAll(with new: [String: Shortcut]) {
        // A hand-edited file could give one key to two actions; the first by name wins.
        var used: Set<KeyCombo> = []
        var result: [String: Shortcut] = [:]
        for (id, shortcut) in new.sorted(by: { $0.key < $1.key }) where used.insert(shortcut.combo).inserted {
            result[id] = Shortcut(combo: shortcut.combo, worksEverywhere: shortcut.worksEverywhere && shortcut.combo.canWorkEverywhere)
        }
        shortcuts = result
        save()
    }

    private func save() {
        defaults.set(try? JSONEncoder().encode(shortcuts), forKey: Self.storageKey)
    }
}
