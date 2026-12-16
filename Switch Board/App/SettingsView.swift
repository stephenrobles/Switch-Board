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
            Section("MultiView") {
                Picker("Clicking a picture", selection: $preferences.tileClick) {
                    ForEach(TileClick.allCases, id: \.self) { Text($0.title) }
                }
                Toggle("Keep the MultiView window on top", isOn: $preferences.keepsMultiviewOnTop)
            }
            Section("Updates") {
                Toggle("Check for updates automatically", isOn: $updater.automaticallyChecksForUpdates)
                Button("Check for Updates…") { updater.checkForUpdates() }
                    .disabled(!updater.canCheckForUpdates)
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
    }
}
