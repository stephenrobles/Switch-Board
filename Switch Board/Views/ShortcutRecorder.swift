import SwiftUI

/// Shows an action's key. Click it, then press the new key.
struct ShortcutRecorder: View {
    let actionID: String
    @Environment(AppModel.self) private var model

    var body: some View {
        let center = model.shortcuts!
        let isRecording = center.recordingActionID == actionID
        let shortcut = center.store.shortcuts[actionID]
        HStack(spacing: 4) {
            Button {
                isRecording ? center.cancelRecording() : center.beginRecording(actionID)
            } label: {
                Text(isRecording ? "Press a key" : shortcut?.combo.display ?? "Add Key")
                    .foregroundStyle(shortcut == nil && !isRecording ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
                    .fontWeight(shortcut == nil || isRecording ? .regular : .semibold)
                    .frame(width: 104)
            }
            .overlay {
                if isRecording { Capsule().strokeBorder(.tint, lineWidth: 2) }
            }
            .help("Click, then press a key. Esc cancels, Delete removes the shortcut.")
            .accessibilityLabel(shortcut.map { "Shortcut \($0.combo.display)" } ?? "Add shortcut")

            Button("Remove Shortcut", systemImage: "xmark.circle.fill") { center.clear(actionID) }
                .labelStyle(.iconOnly)
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .opacity(shortcut == nil ? 0 : 1)
                .disabled(shortcut == nil)
        }
    }
}

/// Whether a shortcut works while another app is in front.
struct WorksEverywhereToggle: View {
    let actionID: String
    var showsLabel = true
    @Environment(AppModel.self) private var model

    var body: some View {
        let center = model.shortcuts!
        let shortcut = center.store.shortcuts[actionID]
        let isAllowed = shortcut?.combo.canWorkEverywhere ?? false
        let isRefused = center.refusedHotKeys.contains(actionID)
        HStack(spacing: 4) {
            if isRefused {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.yellow)
                    .help("Another app already uses this key everywhere, so it works only in Switch Board.")
                    .accessibilityLabel("Key is used by another app")
            }
            if !isAllowed, let combo = center.store.comboInOtherApps(for: actionID) {
                Text("\(combo.display) in other apps")
                    .foregroundStyle(.secondary)
            } else {
                Toggle("Works in other apps", isOn: Binding(
                    get: { shortcut?.worksEverywhere ?? false },
                    set: { center.setWorksEverywhere($0, for: actionID) }
                ))
                .toggleStyle(.checkbox)
                .labelsVisibility(showsLabel ? .automatic : .hidden)
                .disabled(!isAllowed)
                .help(isAllowed ? "Runs the action even when another app is in front." : "Needs ⌘, ⌥ or ⌃ in the shortcut, or a function key. Settings can make plain keys work with ⌃⌥ held.")
            }
        }
    }
}

struct ShortcutPopover: View {
    let title: String
    let actionID: String
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline)
            ShortcutRecorder(actionID: actionID)
            WorksEverywhereToggle(actionID: actionID)
        }
        .padding(16)
        .onAppear { model.shortcuts.beginRecording(actionID) }
        .onDisappear {
            if model.shortcuts.recordingActionID == actionID { model.shortcuts.cancelRecording() }
        }
    }
}

/// Menu items that copy a script for an action, for automation apps such as Keyboard Maestro.
struct CopyScriptButtons: View {
    let actionID: String
    @Environment(AppModel.self) private var model

    var body: some View {
        if let item = model.catalog[actionID] {
            let name = model.catalog.scriptName(item)
            Button("Copy AppleScript") { copy(ActionScript.appleScript(name)) }
            Button("Copy Shell Command") { copy(ActionScript.shellCommand(name)) }
        }
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}
