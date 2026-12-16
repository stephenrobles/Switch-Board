import SwiftUI

/// The menu under the menu bar icon: what is on, and the way back to the windows.
struct MenuBarMenu: View {
    @Environment(AppModel.self) private var model
    @Environment(AppUpdater.self) private var updater
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Text(model.connectionNote ?? model.state.modelName)
        if model.isReady {
            Text("Program: \(name(of: model.state.program))")
            Text("Preview: \(name(of: model.state.preview))")
        }

        Divider()
        Button("Show Controls") { model.show(WindowID.controls) }
        Button("MultiView") { model.show(WindowID.multiview) }
        Button("Keyboard Shortcuts…") { model.show(WindowID.shortcuts) }

        Divider()
        Button("Settings…") {
            NSApp.activate()
            openSettings()
        }
        UpdateButton(updater: updater)
        Button("Quit Switch Board") { NSApp.terminate(nil) }
    }

    private func name(of source: Int) -> String {
        model.profile.sources.first { $0.id == source }?.name ?? "None"
    }
}

/// The app icon's shape: filled while connected to an ATEM, outlined while not.
struct MenuBarIcon: View {
    let isConnected: Bool

    var body: some View {
        Image(nsImage: isConnected ? Self.connected : Self.disconnected)
            .accessibilityLabel(isConnected ? "Switch Board" : "Switch Board, not connected")
    }

    private static let connected = draw(filled: true)
    private static let disconnected = draw(filled: false)

    private static func draw(filled: Bool) -> NSImage {
        let image = NSImage(size: NSSize(width: 17, height: 14), flipped: false) { _ in
            let pictures = (0..<2).map { NSRect(x: 9.25 * Double($0), y: 6.5, width: 7.75, height: 7.5) }
            let buttons = (0..<4).map { NSRect(x: 4.625 * Double($0), y: 0, width: 3.125, height: 5) }
            NSColor.black.set()
            for rect in pictures + buttons {
                if filled {
                    NSBezierPath(roundedRect: rect, xRadius: 1.25, yRadius: 1.25).fill()
                } else {
                    NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 0.9, yRadius: 0.9).stroke()
                }
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}
