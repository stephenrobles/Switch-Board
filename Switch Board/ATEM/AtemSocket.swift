import Foundation
import Network

/// The ATEM control connection: UDP port 9910 with its own handshake, acknowledgements and resends.
/// Reconnects by itself until `stop()`. All state lives on `queue`; events arrive on that queue too.
nonisolated final class AtemSocket: @unchecked Sendable {
    enum Event: Sendable {
        case connecting
        case established(address: String?)
        case commands([AtemCommand])
        case lost
        /// The ATEM answered but turned the connection down, which it does when its few slots are taken.
        case refused
    }

    static let defaultPort: NWEndpoint.Port = 9910

    private struct Flags {
        static let ackRequest = 0x01, hello = 0x02, resend = 0x04, resendRequest = 0x08, ack = 0x10
    }

    private struct InFlight {
        let id: Int
        var packet: [UInt8]
        var lastSent: DispatchTime
        var resends = 0
    }

    private let endpoint: NWEndpoint
    private let onEvent: @Sendable (Event) -> Void
    private let queue = DispatchQueue(label: "fm.beard.SwitchBoard.atem", qos: .userInteractive)

    private var connection: NWConnection?
    private var timer: DispatchSourceTimer?
    private var isStopped = false
    private var isEstablished = false
    private var sessionID = 0
    private var nextPacketID = 1
    private var lastReceivedID = 0
    private var outOfOrder: [Int: [UInt8]] = [:]
    private var inFlight: [InFlight] = []
    private var lastHeard = DispatchTime.now()
    private var nextHello = DispatchTime.now()
    private var helloAttempts = 0

    private static let packetIDLimit = 1 << 15
    private static let resendAfter: DispatchTimeInterval = .milliseconds(60)
    private static let maxResends = 15
    private static let silenceLimit: DispatchTimeInterval = .seconds(5)
    private static let maxBody = 1380

    init(endpoint: NWEndpoint, onEvent: @escaping @Sendable (Event) -> Void) {
        self.endpoint = endpoint
        self.onEvent = onEvent
    }

    func start() {
        queue.async { [self] in
            open()
            let timer = DispatchSource.makeTimerSource(queue: queue)
            timer.schedule(deadline: .now() + .milliseconds(20), repeating: .milliseconds(20), leeway: .milliseconds(5))
            timer.setEventHandler { [weak self] in self?.tick() }
            timer.resume()
            self.timer = timer
        }
    }

    func stop() {
        queue.async { [self] in
            isStopped = true
            timer?.cancel()
            timer = nil
            connection?.cancel()
            connection = nil
        }
    }

    /// Sends commands in order, packed into as few packets as fit. Dropped when not connected:
    /// replaying a cut seconds later, after a reconnect, would be worse than losing it.
    func send(_ commands: [AtemCommand]) {
        guard !commands.isEmpty else { return }
        queue.async { [self] in
            guard isEstablished else { return }
            var body: [UInt8] = []
            for command in commands {
                let block = command.encoded
                if !body.isEmpty, body.count + block.count > Self.maxBody {
                    sendReliably(body)
                    body = []
                }
                body += block
            }
            sendReliably(body)
        }
    }

    // MARK: - Connection

    private func open() {
        connection?.cancel()
        isEstablished = false
        sessionID = 0
        nextPacketID = 1
        lastReceivedID = 0
        outOfOrder = [:]
        inFlight = []
        lastHeard = .now()

        let parameters = NWParameters.udp
        // ATEMs speak IPv4 only.
        (parameters.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options)?.version = .v4
        let connection = NWConnection(to: endpoint, using: parameters)
        self.connection = connection
        connection.stateUpdateHandler = { [weak self, weak connection] state in
            guard let self, let connection, connection === self.connection else { return }
            switch state {
            case .ready:
                self.sendHello()
                self.receive(on: connection)
            case .failed:
                self.reopenSoon()
            default:
                break
            }
        }
        onEvent(.connecting)
        scheduleNextHello()
        connection.start(queue: queue)
    }

    private func scheduleNextHello() {
        // 1, 2, 4, then every 5 seconds.
        let delay = min(5, 1 << min(helloAttempts, 3))
        helloAttempts += 1
        nextHello = .now() + .seconds(delay)
    }

    private func reopenSoon() {
        let wasEstablished = isEstablished
        isEstablished = false
        connection?.cancel()
        connection = nil
        if wasEstablished { onEvent(.lost) }
        scheduleNextHello()
    }

    private func sendHello() {
        transmit([0x10, 0x14, 0x53, 0xab, 0, 0, 0, 0, 0, 0x3a, 0, 0, 0x01, 0, 0, 0, 0, 0, 0, 0])
    }

    private func tick() {
        guard !isStopped else { return }
        let now = DispatchTime.now()
        guard isEstablished else {
            // A fresh socket for every attempt, so a changed address or interface is picked up.
            if now >= nextHello { open() }
            return
        }
        if now > lastHeard + Self.silenceLimit {
            helloAttempts = 0
            onEvent(.lost)
            open()
            return
        }
        for index in inFlight.indices where now > inFlight[index].lastSent + Self.resendAfter {
            guard inFlight[index].resends < Self.maxResends else {
                helloAttempts = 0
                onEvent(.lost)
                open()
                return
            }
            inFlight[index].resends += 1
            inFlight[index].lastSent = now
            inFlight[index].packet[0] |= UInt8(Flags.resend << 3)
            transmit(inFlight[index].packet)
        }
    }

    // MARK: - Receiving

    private func receive(on connection: NWConnection) {
        connection.receiveMessage { [weak self, weak connection] data, _, _, error in
            guard let self, let connection, connection === self.connection, !self.isStopped else { return }
            if let data { self.handle([UInt8](data)) }
            if error != nil {
                // Nothing listening yet, or the network went away. The timer tries again.
                self.reopenSoon()
            } else if connection === self.connection {
                self.receive(on: connection)
            }
        }
    }

    private func handle(_ packet: [UInt8]) {
        let reader = PayloadReader(packet)
        guard packet.count >= 12, reader.u16(0) & 0x07ff == packet.count else { return }
        let flags = reader.u8(0) >> 3
        let packetID = reader.u16(10)
        lastHeard = .now()
        sessionID = reader.u16(2)

        if flags & Flags.hello != 0 {
            switch reader.u8(12) {
            case 2:
                isEstablished = true
                helloAttempts = 0
                lastReceivedID = packetID
                sendAck(packetID)
                onEvent(.established(address: remoteAddress))
            case 3:
                onEvent(.refused)
                helloAttempts = 3
                scheduleNextHello()
            default:
                // The ATEM is closing or restarting the session.
                if isEstablished {
                    onEvent(.lost)
                    open()
                }
            }
            return
        }
        guard isEstablished else { return }

        if flags & Flags.resendRequest != 0 {
            let from = reader.u16(6)
            for index in inFlight.indices where !Self.isCovered(inFlight[index].id, by: from - 1) {
                inFlight[index].lastSent = .now()
                transmit(inFlight[index].packet)
            }
        }
        if flags & Flags.ack != 0 {
            let acknowledged = reader.u16(4)
            inFlight.removeAll { Self.isCovered($0.id, by: acknowledged) }
        }
        if flags & Flags.ackRequest != 0 {
            receiveInOrder(Array(packet.dropFirst(12)), id: packetID)
        }
    }

    /// Delivers command packets strictly in sequence, holding any that arrive early.
    private func receiveInOrder(_ body: [UInt8], id: Int) {
        let distance = (id - lastReceivedID + Self.packetIDLimit) % Self.packetIDLimit
        if distance == 0 || distance > Self.packetIDLimit / 2 {
            sendAck(lastReceivedID)
            return
        }
        outOfOrder[id] = body
        var commands: [AtemCommand] = []
        while let next = outOfOrder.removeValue(forKey: (lastReceivedID + 1) % Self.packetIDLimit) {
            lastReceivedID = (lastReceivedID + 1) % Self.packetIDLimit
            commands += AtemCommand.decode(next)
        }
        sendAck(lastReceivedID)
        if !commands.isEmpty { onEvent(.commands(commands)) }
    }

    /// Whether `id` is at or before `ack`, allowing for the 15-bit wrap.
    static func isCovered(_ id: Int, by ack: Int) -> Bool {
        (ack - id + 2 * packetIDLimit) % packetIDLimit < packetIDLimit / 2
    }

    private var remoteAddress: String? {
        guard let endpoint = connection?.currentPath?.remoteEndpoint else { return nil }
        return endpoint.hostAddress
    }

    // MARK: - Sending

    private func sendReliably(_ body: [UInt8]) {
        let id = nextPacketID
        nextPacketID = (nextPacketID + 1) % Self.packetIDLimit
        let packet = header(flags: Flags.ackRequest, length: 12 + body.count, packetID: id) + body
        inFlight.append(InFlight(id: id, packet: packet, lastSent: .now()))
        transmit(packet)
    }

    private func sendAck(_ id: Int) {
        transmit(header(flags: Flags.ack, length: 12, ack: id))
    }

    private func header(flags: Int, length: Int, ack: Int = 0, packetID: Int = 0) -> [UInt8] {
        var writer = PayloadWriter(size: 12)
        writer.u16(flags << 11 | length, at: 0)
        writer.u16(sessionID, at: 2)
        writer.u16(ack, at: 4)
        writer.u16(packetID, at: 10)
        return writer.bytes
    }

    private func transmit(_ packet: [UInt8]) {
        connection?.send(content: Data(packet), completion: .idempotent)
    }
}

extension NWEndpoint {
    /// The bare address of a resolved endpoint, without the interface suffix.
    nonisolated var hostAddress: String? {
        guard case let .hostPort(host, _) = self else { return nil }
        return "\(host)".split(separator: "%").first.map(String.init)
    }
}
