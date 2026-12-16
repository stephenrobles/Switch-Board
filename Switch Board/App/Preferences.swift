import Foundation
import Observation

nonisolated enum TileClick: String, CaseIterable, Sendable {
    case previewThenProgram, program

    var title: String {
        switch self {
        case .previewThenProgram: "Click for Preview, double-click for Program"
        case .program: "Click for Program"
        }
    }
}

@Observable
final class Preferences {
    @ObservationIgnored private let defaults = UserDefaults.standard

    var reconnectsAtLaunch: Bool { didSet { defaults.set(reconnectsAtLaunch, forKey: "reconnectsAtLaunch") } }
    var tileClick: TileClick { didSet { defaults.set(tileClick.rawValue, forKey: "tileClick") } }
    var keepsMultiviewOnTop: Bool { didSet { defaults.set(keepsMultiviewOnTop, forKey: "keepsMultiviewOnTop") } }
    /// The last address typed in, offered again next time.
    var typedAddress: String { didSet { defaults.set(typedAddress, forKey: "typedAddress") } }

    var lastTarget: SwitcherTarget? {
        get { decode("lastTarget") }
        set { encode(newValue, "lastTarget") }
    }

    /// What the last ATEM had, so its actions can be given shortcuts while it is off.
    var profile: SwitcherProfile? {
        get { decode("profile") }
        set { encode(newValue, "profile") }
    }

    init() {
        defaults.register(defaults: ["reconnectsAtLaunch": true])
        reconnectsAtLaunch = defaults.bool(forKey: "reconnectsAtLaunch")
        tileClick = defaults.string(forKey: "tileClick").flatMap(TileClick.init) ?? .previewThenProgram
        keepsMultiviewOnTop = defaults.bool(forKey: "keepsMultiviewOnTop")
        typedAddress = defaults.string(forKey: "typedAddress") ?? ""
    }

    private func decode<T: Decodable>(_ key: String) -> T? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }

    private func encode<T: Encodable>(_ value: T?, _ key: String) {
        defaults.set(value.flatMap { try? JSONEncoder().encode($0) }, forKey: key)
    }
}
