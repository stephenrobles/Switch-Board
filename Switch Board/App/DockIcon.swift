import AppKit
import Observation

/// Honors "Show Switch Board in the Dock". With it off, Switch Board is still in the Dock while one of
/// its windows is open, so the window has the menus and full screen any other app's has, and leaves when
/// the last one closes.
final class DockIcon {
    private let preferences: Preferences

    init(preferences: Preferences) {
        self.preferences = preferences
    }

    func start() {
        let center = NotificationCenter.default
        // Posted when a window appears, even one that opens without taking the focus.
        center.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.apply() }
        }
        center.addObserver(forName: NSWindow.willCloseNotification, object: nil, queue: .main) { [weak self] note in
            let closing = note.object as? NSWindow
            MainActor.assumeIsolated { self?.apply(closing: closing) }
        }
        Task { [weak self, preferences] in
            for await _ in Observations({ preferences.showsInDock }) { self?.apply() }
        }
    }

    private func apply(closing: NSWindow? = nil) {
        let hasWindow = NSApp.windows.contains {
            $0 !== closing && $0.canBecomeMain && ($0.isVisible || $0.isMiniaturized)
        }
        let policy: NSApplication.ActivationPolicy = preferences.showsInDock || hasWindow ? .regular : .accessory
        guard NSApp.activationPolicy() != policy else { return }
        NSApp.setActivationPolicy(policy)
        // Otherwise the window would open behind the app in front, and without its menus.
        if policy == .regular, hasWindow { NSApp.activate() }
    }
}
