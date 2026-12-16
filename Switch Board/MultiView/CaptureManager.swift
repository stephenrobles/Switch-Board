import AVFoundation
import Observation

/// Finds video capture devices and shows one of them. The ATEM has no way to send its MultiView
/// over the network, so the picture comes from its HDMI output through a capture device.
@Observable
final class CaptureManager {
    nonisolated struct Source: Identifiable, Equatable {
        let id: String
        let name: String
        /// The ATEM's own USB webcam output carries Program, never the MultiView.
        let isAtemWebcam: Bool
    }

    enum Status: Equatable {
        case off, starting, running, denied, failed(String)
    }

    private(set) var sources: [Source] = []
    private(set) var status = Status.off
    private(set) var aspectRatio: CGFloat = 16 / 9
    /// The chosen device, or nil for the drawn MultiView.
    private(set) var selectedID: String?

    @ObservationIgnored let session = AVCaptureSession()
    @ObservationIgnored private let queue = DispatchQueue(label: "fm.beard.SwitchBoard.capture", qos: .userInitiated)
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var isVisible = false
    @ObservationIgnored private var attempt = 0
    @ObservationIgnored private var activity: NSObjectProtocol?

    private static let storageKey = "videoSource"
    private static let drawn = "drawn"

    var selectedSource: Source? { sources.first { $0.id == selectedID } }

    /// Starts watching for devices and shows the chosen one. Called when the MultiView window opens.
    func windowOpened() {
        isVisible = true
        if observers.isEmpty {
            for name in [AVCaptureDevice.wasConnectedNotification, AVCaptureDevice.wasDisconnectedNotification] {
                observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.refresh() }
                })
            }
            observers.append(NotificationCenter.default.addObserver(forName: AVCaptureSession.runtimeErrorNotification, object: session, queue: .main) { [weak self] note in
                let message = (note.userInfo?[AVCaptureSessionErrorKey] as? Error)?.localizedDescription
                MainActor.assumeIsolated { self?.fail(message ?? "The video stopped.") }
            })
        }
        refresh()
    }

    func windowClosed() {
        isVisible = false
        stop()
    }

    func select(_ id: String?) {
        UserDefaults.standard.set(id ?? Self.drawn, forKey: Self.storageKey)
        selectedID = id
        restart()
    }

    func restart() {
        stop()
        guard isVisible, let selectedID else { return }
        status = .starting
        let attempt = attempt
        Task {
            guard await AVCaptureDevice.requestAccess(for: .video) else {
                if attempt == self.attempt { status = .denied }
                return
            }
            if attempt == self.attempt { start(selectedID) }
        }
    }

    // MARK: - Devices

    private func refresh() {
        let discovery = AVCaptureDevice.DiscoverySession(deviceTypes: [.external], mediaType: .video, position: .unspecified)
        sources = discovery.devices.map { device in
            let name = device.localizedName
            return Source(id: device.uniqueID, name: name, isAtemWebcam: name.contains("ATEM") || name == "Blackmagic Design")
        }
        let chosen = UserDefaults.standard.string(forKey: Self.storageKey)
        let wanted: String? = switch chosen {
        case Self.drawn: nil
        case nil: sources.first(where: Self.looksLikeCapture)?.id
        default: sources.contains { $0.id == chosen } ? chosen : nil
        }
        if wanted != selectedID || (wanted != nil && status == .off) {
            selectedID = wanted
            restart()
        }
    }

    /// With nothing chosen yet, start with a device that is clearly an HDMI capture device, and never with a webcam.
    private nonisolated static func looksLikeCapture(_ source: Source) -> Bool {
        let names = ["cam link", "capture", "hdmi", "ultrastudio", "decklink", "elgato", "magewell", "avermedia", "usb video", "usb3"]
        return !source.isAtemWebcam && names.contains { source.name.localizedCaseInsensitiveContains($0) }
    }

    // MARK: - Session

    private func start(_ id: String) {
        guard let device = AVCaptureDevice(uniqueID: id) else {
            fail("The video device was unplugged.")
            return
        }
        let attempt = attempt
        let session = session
        queue.async {
            do {
                let input = try AVCaptureDeviceInput(device: device)
                session.beginConfiguration()
                session.inputs.forEach(session.removeInput)
                guard session.canAddInput(input) else {
                    session.commitConfiguration()
                    DispatchQueue.main.async { MainActor.assumeIsolated { self.fail("This device can’t be used for video.", attempt) } }
                    return
                }
                session.addInput(input)
                session.commitConfiguration()
                // Held locked until the session runs, or the session picks its own format again.
                try device.lockForConfiguration()
                if let format = Self.bestFormat(of: device) { device.activeFormat = format }
                session.startRunning()
                device.unlockForConfiguration()
                let size = CMVideoFormatDescriptionGetPresentationDimensions(device.activeFormat.formatDescription, usePixelAspectRatio: true, useCleanAperture: true)
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        guard attempt == self.attempt else { return }
                        if size.width > 0, size.height > 0 { self.aspectRatio = size.width / size.height }
                        self.status = .running
                        self.keepDisplayAwake()
                    }
                }
            } catch {
                let message = error.localizedDescription
                DispatchQueue.main.async { MainActor.assumeIsolated { self.fail(message, attempt) } }
            }
        }
    }

    /// The MultiView is 1080p at most, so anything larger only costs time. Then the most frames a second.
    private nonisolated static func bestFormat(of device: AVCaptureDevice) -> AVCaptureDevice.Format? {
        func rank(_ format: AVCaptureDevice.Format) -> (Int, Double) {
            let size = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
            let pixels = Int(size.width) * Int(size.height)
            let rate = format.videoSupportedFrameRateRanges.map(\.maxFrameRate).max() ?? 0
            return (size.width > 1920 ? -pixels : pixels, rate)
        }
        return device.formats.max { rank($0) < rank($1) }
    }

    private func stop() {
        attempt += 1
        status = .off
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
        let session = session
        queue.async { if session.isRunning { session.stopRunning() } }
    }

    private func fail(_ message: String, _ failedAttempt: Int? = nil) {
        guard failedAttempt == nil || failedAttempt == attempt else { return }
        stop()
        status = .failed(message)
    }

    private func keepDisplayAwake() {
        guard activity == nil else { return }
        activity = ProcessInfo.processInfo.beginActivity(options: .idleDisplaySleepDisabled, reason: "Showing the MultiView")
    }
}
