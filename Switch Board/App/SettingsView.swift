import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppUpdater.self) private var updater

    var body: some View {
        @Bindable var preferences = model.preferences
        @Bindable var updater = updater
        Form {
            Section("Connection") {
                Toggle("Reconnect to the last ATEM when Switch Board opens", isOn: $preferences.reconnectsAtLaunch)
            }
            Section {
                Toggle("Show Switch Board in the menu bar", isOn: $preferences.showsInMenuBar)
                Toggle("Show Switch Board in the Dock", isOn: $preferences.showsInDock)
            } header: {
                Text("Menu Bar and Dock")
            } footer: {
                Text(backgroundNote)
            }
            Section {
                Toggle("Use plain keys in other apps by holding ⌃⌥", isOn: Binding(
                    get: { model.shortcuts.store.addsControlOptionInOtherApps },
                    set: { model.shortcuts.setAddsControlOptionInOtherApps($0) }
                ))
            } header: {
                Text("Keyboard Shortcuts")
            } footer: {
                Text("In any other app, ⌃⌥1 does what 1 does in Switch Board. The same goes for Space, Return and other keys without ⌘, ⌃ or ⌥.")
            }
            Section("MultiView") {
                Picker("Clicking a picture", selection: $preferences.tileClick) {
                    ForEach(TileClick.allCases, id: \.self) { Text($0.title) }
                }
                Toggle("Keep the MultiView window on top", isOn: $preferences.keepsMultiviewOnTop)
            }
            if AppUpdater.isAvailable {
                Section("Updates") {
                    Toggle("Check for updates automatically", isOn: $updater.automaticallyChecksForUpdates)
                    UpdateButton(updater: updater)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var backgroundNote: String {
        let running = "Switch Board keeps running when you close its windows, and so do shortcuts that work in other apps."
        return switch (model.preferences.showsInMenuBar, model.preferences.showsInDock) {
        case (_, true): running
        case (true, false): running + " While a window is open, it is in the Dock too."
        case (false, false): running + " While a window is open, it is in the Dock too. To get back with none open, open Switch Board from Applications again."
        }
    }
}
