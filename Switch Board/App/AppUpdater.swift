#if APPSTORE
import Observation
import SwiftUI

/// The App Store delivers updates, so this build has no updater. The stand-in keeps the menus and
/// settings the same in both.
@Observable
final class AppUpdater {
    static let isAvailable = false
    var automaticallyChecksForUpdates = false
}

struct UpdateButton: View {
    let updater: AppUpdater
    var body: some View { EmptyView() }
}
#else
import AppKit
import Combine
import Observation
import Sparkle
import SwiftUI

/// Sparkle updates for the direct download, from the feed in Config/Info.plist (SUFeedURL). Updates must be signed with
/// the EdDSA key in the release Mac's keychain (account "switchboard"); see Tools/release.sh.
@Observable
final class AppUpdater: NSObject, SPUStandardUserDriverDelegate {
    static let isAvailable = true

    @ObservationIgnored private var controller: SPUStandardUpdaterController!
    @ObservationIgnored private var cancellable: AnyCancellable?

    private(set) var canCheckForUpdates = false
    /// An update found while Switch Board was in the background, which the menus offer instead.
    private(set) var waitingVersion: String?

    var automaticallyChecksForUpdates: Bool {
        get {
            access(keyPath: \.automaticallyChecksForUpdates)
            return controller.updater.automaticallyChecksForUpdates
        }
        set {
            withMutation(keyPath: \.automaticallyChecksForUpdates) {
                controller.updater.automaticallyChecksForUpdates = newValue
            }
        }
    }

    override init() {
        super.init()
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: self)
        cancellable = controller.updater.publisher(for: \.canCheckForUpdates)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.canCheckForUpdates = $0 }
    }

    func checkForUpdates() {
        NSApp.activate()
        controller.checkForUpdates(nil)
    }

    // MARK: - SPUStandardUserDriverDelegate

    var supportsGentleScheduledUpdateReminders: Bool { true }

    /// Never over another app, which may be what the cameras are showing.
    func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool) -> Bool {
        immediateFocus && NSApp.isActive
    }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        waitingVersion = handleShowingUpdate ? nil : update.displayVersionString
    }

    func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) { waitingVersion = nil }

    func standardUserDriverWillFinishUpdateSession() { waitingVersion = nil }
}

struct UpdateButton: View {
    let updater: AppUpdater

    var body: some View {
        Button(updater.waitingVersion.map { "Update to Switch Board \($0)…" } ?? "Check for Updates…") { updater.checkForUpdates() }
            .disabled(!updater.canCheckForUpdates)
    }
}
#endif
