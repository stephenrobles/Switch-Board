import Foundation
import Network
import Observation

/// An ATEM seen on the local network.
struct DiscoveredSwitcher: Identifiable, Equatable {
    /// The name the ATEM announces, which is also what Bonjour needs to find it again.
    let name: String
    let model: String
    var address: String?
    var id: String { name }
}

/// Watches the network for ATEMs. Blackmagic devices announce themselves as `_blackmagic._tcp`;
/// the `class` entry tells switchers apart from HyperDecks and the rest.
@Observable
final class AtemDiscovery {
    nonisolated static let serviceType = "_blackmagic._tcp"

    private(set) var switchers: [DiscoveredSwitcher] = []
    /// Set when macOS has not granted (or has refused) access to the local network.
    private(set) var isBlocked = false

    @ObservationIgnored private var browser: NWBrowser?
    @ObservationIgnored private var resolvers: [String: NWConnection] = [:]

    func start() {
        guard browser == nil else { return }
        let browser = NWBrowser(for: .bonjourWithTXTRecord(type: Self.serviceType, domain: nil), using: .udp)
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            MainActor.assumeIsolated { self?.update(with: results) }
        }
        browser.stateUpdateHandler = { [weak self] state in
            MainActor.assumeIsolated {
                switch state {
                case .ready: self?.isBlocked = false
                case .waiting, .failed: self?.isBlocked = true
                default: break
                }
            }
        }
        browser.start(queue: .main)
        self.browser = browser
    }

    /// Starts over, for after the person has allowed local network access in System Settings.
    func restart() {
        browser?.cancel()
        browser = nil
        start()
    }

    private func update(with results: Set<NWBrowser.Result>) {
        var found: [String: DiscoveredSwitcher] = [:]
        for result in results {
            guard case let .service(name, _, _, _) = result.endpoint,
                  case let .bonjour(record) = result.metadata,
                  record["class"] == "AtemSwitcher" else { continue }
            let model = (record["name"] ?? "ATEM").replacingOccurrences(of: "Blackmagic ", with: "")
            let known = switchers.first { $0.name == name }
            found[name] = DiscoveredSwitcher(name: name, model: model, address: known?.address)
            if known?.address == nil, resolvers[name] == nil { resolve(name) }
        }
        for (name, resolver) in resolvers where found[name] == nil {
            resolver.cancel()
            resolvers[name] = nil
        }
        switchers = found.values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Looks up the address to show in the list. Opening a UDP connection sends nothing to the ATEM.
    private func resolve(_ name: String) {
        let parameters = NWParameters.udp
        (parameters.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options)?.version = .v4
        let connection = NWConnection(to: Self.endpoint(named: name), using: parameters)
        resolvers[name] = connection
        connection.stateUpdateHandler = { [weak self, weak connection] state in
            MainActor.assumeIsolated {
                guard case .ready = state, let self, let connection else { return }
                if let index = self.switchers.firstIndex(where: { $0.name == name }) {
                    self.switchers[index].address = connection.currentPath?.remoteEndpoint?.hostAddress
                }
                connection.cancel()
                self.resolvers[name] = nil
            }
        }
        connection.start(queue: .main)
    }

    nonisolated static func endpoint(named name: String) -> NWEndpoint {
        .service(name: name, type: serviceType, domain: "local.", interface: nil)
    }
}

/// Which ATEM to connect to: one found by name, one at an address the person typed, or the simulated one.
nonisolated enum SwitcherTarget: Codable, Equatable, Sendable {
    case discovered(name: String)
    case address(String)
    case demo

    var displayName: String {
        switch self {
        case .discovered(let name): name
        case .address(let address): address
        case .demo: DemoSwitcher.modelName
        }
    }

    /// Nil for the demo, which isn't on the network.
    var endpoint: NWEndpoint? {
        switch self {
        case .discovered(let name):
            return AtemDiscovery.endpoint(named: name)
        case .address(let address):
            let parts = address.split(separator: ":")
            let port = parts.count == 2 ? NWEndpoint.Port(String(parts[1])) : nil
            return .hostPort(host: NWEndpoint.Host(String(parts.first ?? "")), port: port ?? AtemSocket.defaultPort)
        case .demo:
            return nil
        }
    }

    /// Accepts an IPv4 address or a host name, with an optional port. Nil when it can't be one.
    init?(typed text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard (1...2).contains(parts.count), let host = parts.first, !host.isEmpty else { return nil }
        if parts.count == 2, NWEndpoint.Port(parts[1]) == nil { return nil }
        if host.allSatisfy({ $0.isNumber || $0 == "." }) {
            guard host.split(separator: ".", omittingEmptySubsequences: false).count == 4,
                  IPv4Address(host) != nil else { return nil }
        } else {
            let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-."))
            guard host.unicodeScalars.allSatisfy(allowed.contains) else { return nil }
        }
        self = .address(trimmed)
    }
}
