import SwiftUI

@main
struct SwitchBoardApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        Window("Switch Board", id: WindowID.controls) {
            ControlView()
                .appEnvironment(delegate)
        }
        .defaultSize(width: 980, height: 700)
        .commands { AppCommands(model: delegate.model, updater: delegate.updater) }

        Window("MultiView", id: WindowID.multiview) {
            MultiviewScreen()
                .appEnvironment(delegate)
        }
        .defaultSize(width: 1120, height: 682)
        .defaultLaunchBehavior(.suppressed)
        // Restored in full screen after a crash or restart, its toolbar would stay over the picture.
        .restorationBehavior(.disabled)
        // macOS refuses full screen to auxiliary windows, which is what SwiftUI makes of a second window.
        .windowManagerRole(.principal)
        .windowToolbarStyle(.unifiedCompact)
        .commandsRemoved()

        Window("Keyboard Shortcuts", id: WindowID.shortcuts) {
            ShortcutsView()
                .appEnvironment(delegate)
        }
        .defaultSize(width: 820, height: 620)
        .defaultLaunchBehavior(.suppressed)
        .commandsRemoved()

        Settings {
            SettingsView()
                .appEnvironment(delegate)
        }

        // Dragging the icon out of the menu bar switches the setting off too.
        MenuBarExtra(isInserted: Bindable(delegate.model.preferences).showsInMenuBar) {
            MenuBarMenu()
                .appEnvironment(delegate)
        } label: {
            MenuBarIcon(isConnected: delegate.model.isReady)
        }
    }
}

private extension View {
    func appEnvironment(_ delegate: AppDelegate) -> some View {
        environment(delegate.model)
            .environment(delegate.updater)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Static because scripts reach the app through NSApplication, whose delegate is SwiftUI's own.
    static let model = AppModel()
    var model: AppModel { Self.model }
    let updater = AppUpdater()
    private lazy var dockIcon = DockIcon(preferences: model.preferences)

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
        // Dark throughout, as control rooms are: lit buttons and pictures stand out, and nothing glares.
        NSApp.appearance = NSAppearance(named: .darkAqua)
        dockIcon.start()
        // Unit tests run inside the app, and must not connect to a real ATEM.
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil { model.start() }
    }

    /// Shortcuts that work in other apps keep working with every window closed. Opening Switch Board
    /// again, from the Dock or from Applications, brings the controls back.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !hasVisibleWindows { model.show(WindowID.controls) }
        return true
    }
}

struct AppCommands: Commands {
    let model: AppModel
    let updater: AppUpdater
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        // The menus exist from launch, even when Switch Board opens without a window, as it does when it
        // is opened in the background.
        let _ = (model.openWindow = { [openWindow] in openWindow(id: $0) })
        CommandGroup(after: .appInfo) {
            UpdateButton(updater: updater)
        }
        CommandGroup(replacing: .newItem) {
            Button("Disconnect") { model.disconnect() }
                .disabled(model.target == nil)
        }
        CommandGroup(before: .toolbar) {
            Button("Controls") { openWindow(id: WindowID.controls) }
                .keyboardShortcut("1")
            Button("MultiView") { openWindow(id: WindowID.multiview) }
                .keyboardShortcut("2")
            Button("Keyboard Shortcuts") { openWindow(id: WindowID.shortcuts) }
                .keyboardShortcut("k")
            Divider()
            Button("MultiView Full Screen") { model.perform(.app(.multiViewFullScreen)) }
                .keyboardShortcut("f", modifiers: [.control, .command])
            Toggle("Keep MultiView on Top", isOn: Bindable(model.preferences).keepsMultiviewOnTop)
            Divider()
        }
        CommandMenu("Switcher") {
            // No key equivalents here: the keys people choose are handled by ShortcutCenter.
            ForEach([ActionKind.cut, .auto, .fadeToBlack], id: \.id) { action in
                Button(model.catalog[action.id]?.title ?? "") { model.perform(action) }
            }
            Divider()
            Menu("Preview") {
                ForEach(model.profile.switchableSources) { source in
                    Button(source.name) { model.perform(.preview(source.id)) }
                }
            }
            Menu("Program") {
                ForEach(model.profile.switchableSources) { source in
                    Button(source.name) { model.perform(.program(source.id)) }
                }
            }
        }
    }
}
