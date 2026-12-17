import AppKit
import Carbon.HIToolbox
import Testing
@testable import Switch_Board

struct StateTests {
    @Test func readsARealATEMMiniPro() {
        let state = SwitcherState.connectedForTests()
        #expect(state.isReady)
        #expect(state.modelName == "ATEM Mini Pro")
        #expect(state.keyers.count == 1)
        #expect(state.downstreamKeyers.count == 1)
        #expect(state.outputs == [SourceID.multiView])
        #expect(state.stills.count == 20)
        #expect(state.macros.count == 100)
        #expect(state.videoMode == 11)
        #expect(state.videoModes == [8, 9, 10, 11, 26, 12, 13, 27])
        #expect(state.dveEffects == Array(16...31) + [34])
        #expect(state.supportsStreaming && state.supportsRecording)
        #expect(state.stream.status == .idle)
        #expect(state.recording.status == .idle)
        #expect(state.audioChannels.count == 6)
        #expect(state.orderedSources.prefix(4).map(\.id) == [1, 2, 3, 4])
        #expect(state.multiview.smallQuadrants == 12)
        #expect(state.multiview.windows[0]?.source == SourceID.preview)
        #expect(state.multiview.windows[1]?.source == SourceID.program)
        #expect(state.multiview.windows[5]?.source == 4)
    }

    /// The built-in description, used before an ATEM has ever been connected, must offer the same
    /// actions as the real thing, or shortcuts set early would stop working.
    @Test func builtInProfileMatchesTheRealOne() {
        let real = ActionCatalog(profile: SwitcherState.connectedForTests().profile)
        let builtIn = ActionCatalog(profile: .atemMiniPro)
        let missing = Set(real.items.map(\.id)).symmetricDifference(builtIn.items.map(\.id))
        #expect(missing.isEmpty, "\(missing.sorted())")
    }

    @Test func actionsHaveUniqueNamesAndIDs() {
        let items = ActionCatalog(profile: .atemMiniPro).items
        #expect(items.count > 300)
        #expect(Set(items.map(\.id)).count == items.count)
        #expect(Set(items.map(\.title)).count == items.count)
    }

    @Test func everyActionSendsSomethingUnlessThereIsNothingToDo() {
        let state = SwitcherState.connectedForTests()
        let quiet = ActionCatalog(profile: state.profile).items.filter { $0.kind.commands(for: state).isEmpty }.map(\.id)
        let explained = quiet.filter { id in
            id.hasPrefix("app.") || id == "autoTo.\(state.program)" || id == "settings.videomode.11"
                // There are no stills to step through, and the next transition must keep one part.
                || id.hasPrefix("media.0.step") || id.hasPrefix("next.")
        }
        #expect(quiet == explained, "\(quiet)")
    }

    @Test func followsChanges() {
        let state = SwitcherState.connectedForTests()
        _ = state.apply([AtemCommand("PrgI", [0, 0, 0, 3]), AtemCommand("PrvI", [0, 0, 0, 1, 0, 0, 0, 0]), AtemCommand("TrPs", [0, 1, 0, 0, 0x13, 0x88, 0, 0])])
        #expect(state.program == 3)
        #expect(state.preview == 1)
        #expect(state.transition.position == 5000)
        #expect(state.liveSources.isSuperset(of: [3, 1]))
        _ = state.apply([AtemCommand("KeOn", [0, 0, 1, 0]), AtemCommand("KeBP", size: 20) { $0.u16(2, at: 6) }])
        #expect(state.liveSources.contains(2))
    }

    @Test func survivesShortAndUnknownMessages() {
        let state = SwitcherState.connectedForTests()
        let names = ["_top", "_MeC", "_VMC", "InPr", "PrgI", "KeDV", "FASP", "MPfe", "MPrp", "AuxS", "CCdP", "ColV", "MvIn", "Zzzz"]
        _ = state.apply(names.map { AtemCommand($0) } + names.map { AtemCommand($0, [0xff, 0xff, 0xff]) })
        #expect(state.modelName == "ATEM Mini Pro")
    }

    @Test func unmutingRestoresFollowVideo() {
        let state = SwitcherState.connectedForTests()
        let id = AudioChannelID(input: 1, source: -65280)
        func report(_ mix: AudioMix) {
            _ = state.apply([AtemCommand("FASP", size: 52) { $0.u16(1, at: 0); $0.i64(-65280, at: 8); $0.u8(7, at: 48); $0.u8(mix.rawValue, at: 49) }])
        }
        report(.followVideo)
        #expect(state.mixAfterMuteToggle(id) == .off)
        report(.off)
        #expect(state.mixAfterMuteToggle(id) == .followVideo)
    }

    @Test func gainStepsStopAtTheEnds() {
        #expect(ActionKind.gain(950, steppedBy: 1) == 1000)
        #expect(ActionKind.gain(0, steppedBy: -1) == -100)
        #expect(ActionKind.gain(-5950, steppedBy: -1) == ActionKind.silence)
        #expect(ActionKind.gain(ActionKind.silence, steppedBy: -1) == ActionKind.silence)
        #expect(ActionKind.gain(ActionKind.silence, steppedBy: 1) == -5900)
    }

    @Test func cornerPicturesStayOnScreen() {
        for size in stride(from: 50, through: 900, by: 50) {
            for corner in ScreenCorner.allCases {
                let position = ActionKind.cornerPosition(corner, size: size)
                #expect(abs(position.x) + 16 * size <= 16000)
                #expect(abs(position.y) + 9 * size <= 9000)
            }
        }
    }
}

struct ConnectionTests {
    @Test func acknowledgementsWrap() {
        #expect(AtemSocket.isCovered(5, by: 5))
        #expect(AtemSocket.isCovered(4, by: 5))
        #expect(!AtemSocket.isCovered(6, by: 5))
        #expect(AtemSocket.isCovered(32767, by: 2))
        #expect(!AtemSocket.isCovered(2, by: 32767))
    }

    @Test(arguments: ["192.168.1.240", " 10.0.0.5 ", "atem.local", "127.0.0.1:9911"])
    func acceptsAddresses(_ text: String) { #expect(SwitcherTarget(typed: text) != nil) }

    @Test(arguments: ["", "192.168.1", "192.168.1.300", "1.2.3.4.5", "my atem", "10.0.0.5:port", "http://10.0.0.5", ":9910"])
    func rejectsAddresses(_ text: String) { #expect(SwitcherTarget(typed: text) == nil) }
}

struct LayoutTests {
    @Test func miniLayoutHasBigWindowsOnTop() {
        let tiles = MultiviewLayout(smallQuadrants: 12, isSwapped: false).tiles
        #expect(tiles.count == 10)
        #expect(tiles[0].frame == CGRect(x: 0, y: 0, width: 0.5, height: 0.5))
        #expect(tiles[1].frame == CGRect(x: 0.5, y: 0, width: 0.5, height: 0.5))
        #expect(tiles[2].frame == CGRect(x: 0, y: 0.5, width: 0.25, height: 0.25))
        #expect(tiles[5].frame == CGRect(x: 0.75, y: 0.5, width: 0.25, height: 0.25))
        #expect(tiles[6].frame == CGRect(x: 0, y: 0.75, width: 0.25, height: 0.25))
    }

    @Test func swappingExchangesTheBigWindows() {
        #expect(MultiviewLayout(smallQuadrants: 12, isSwapped: true).tiles[0].frame.minX == 0.5)
    }

    @Test func pictureIsFittedAndCentred() {
        #expect(MultiviewLayout.fittedRect(aspectRatio: 16 / 9, in: CGSize(width: 1600, height: 1000)) == CGRect(x: 0, y: 50, width: 1600, height: 900))
        #expect(MultiviewLayout.fittedRect(aspectRatio: 16 / 9, in: CGSize(width: 2000, height: 900)) == CGRect(x: 200, y: 0, width: 1600, height: 900))
        #expect(MultiviewLayout.fittedRect(aspectRatio: 16 / 9, in: .zero) == .zero)
    }
}

struct ShortcutTests {
    /// A path as the name keeps test settings in the temporary folder, out of ~/Library/Preferences.
    private func makeDefaults() -> UserDefaults {
        UserDefaults(suiteName: NSTemporaryDirectory() + "SwitchBoardTests.\(UUID().uuidString)")!
    }

    private func makeStore() -> ShortcutStore { ShortcutStore(defaults: makeDefaults()) }

    @Test func startsWithTheUsualKeys() {
        let store = makeStore()
        #expect(store[.cut]?.combo.display == "Space")
        #expect(store.actionID(for: KeyCombo(kVK_ANSI_3)) == "preview.3")
        #expect(store.actionID(for: KeyCombo(kVK_ANSI_3, .shift)) == "program.3")
        #expect(store.actionID(for: KeyCombo(kVK_ANSI_Keypad3)) == nil)
    }

    @Test func oneKeyRunsOneAction() {
        let store = makeStore()
        store.assign(KeyCombo(kVK_Space), to: ActionKind.fadeToBlack.id)
        #expect(store[.cut] == nil)
        #expect(store.actionID(for: KeyCombo(kVK_Space)) == "ftb")
    }

    @Test func onlySafeKeysWorkEverywhere() {
        #expect(!KeyCombo(kVK_ANSI_1).canWorkEverywhere)
        #expect(!KeyCombo(kVK_ANSI_1, .shift).canWorkEverywhere)
        #expect(KeyCombo(kVK_ANSI_1, [.control, .option]).canWorkEverywhere)
        #expect(KeyCombo(kVK_F13).canWorkEverywhere)
        let store = makeStore()
        store.setWorksEverywhere(true, for: ActionKind.cut.id)
        #expect(store[.cut]?.worksEverywhere == false)
        // Moving from a key that can to one that can't turns it off again.
        store.assign(KeyCombo(kVK_F13), to: ActionKind.cut.id)
        store.setWorksEverywhere(true, for: ActionKind.cut.id)
        store.assign(KeyCombo(kVK_Space), to: ActionKind.cut.id)
        #expect(store[.cut]?.worksEverywhere == false)
    }

    @Test func savesAndReloads() {
        let defaults = makeDefaults()
        let store = ShortcutStore(defaults: defaults)
        store.assign(KeyCombo(kVK_F5, .command), to: ActionKind.stream(.toggle).id)
        store.clear(ActionKind.cut.id)
        let reloaded = ShortcutStore(defaults: defaults)
        #expect(reloaded[.stream(.toggle)]?.combo == KeyCombo(kVK_F5, .command))
        #expect(reloaded[.cut] == nil)
    }

    @Test func plainKeysWorkInOtherAppsWithControlOption() {
        let defaults = makeDefaults()
        let store = ShortcutStore(defaults: defaults)
        #expect(store.comboInOtherApps(for: "program.3") == nil)
        store.addsControlOptionInOtherApps = true
        #expect(store.comboInOtherApps(for: "program.3")?.display == "⌃⌥⇧3")
        #expect(store.comboInOtherApps(for: "ftb") == nil)
        // A shortcut that can work everywhere by itself keeps its own setting.
        store.assign(KeyCombo(kVK_F5), to: "ftb")
        #expect(store.comboInOtherApps(for: "ftb") == nil)
        store.setWorksEverywhere(true, for: "ftb")
        #expect(store.comboInOtherApps(for: "ftb")?.display == "F5")
        // One key still runs one action.
        store.assign(KeyCombo(kVK_Space, [.control, .option]), to: "ftb")
        #expect(store.comboInOtherApps(for: "cut") == nil)
        #expect(ShortcutStore(defaults: defaults).addsControlOptionInOtherApps)
    }

    @Test func importDropsDuplicateKeys() {
        let store = makeStore()
        let space = Shortcut(combo: KeyCombo(kVK_Space), worksEverywhere: true)
        store.replaceAll(with: ["auto": space, "cut": space])
        #expect(store.shortcuts == ["auto": Shortcut(combo: KeyCombo(kVK_Space))])
    }

    @Test func showsModifiersInMenuOrder() {
        #expect(KeyCombo(kVK_F5, [.command, .shift, .control, .option]).display == "⌃⌥⇧⌘F5")
        #expect(KeyCombo(kVK_ANSI_Keypad7).display == "Keypad 7")
    }
}

struct DemoTests {
    /// A connected demo, with a way to run actions on it.
    private final class Demo {
        let state = SwitcherState()
        let meters = AudioMeters()
        private(set) var switcher: DemoSwitcher!

        init() {
            switcher = DemoSwitcher { [state, meters] event in
                guard case .commands(let commands) = event else { return }
                _ = state.apply(commands)
                meters.apply(commands)
            }
            switcher.start()
        }

        func run(_ action: ActionKind) { switcher.send(action.commands(for: state)) }
    }

    /// Shortcuts set in the demo must work on a real ATEM, and the other way round.
    @Test func offersTheSameActions() {
        let demo = ActionCatalog(profile: Demo().state.profile)
        let builtIn = ActionCatalog(profile: .atemMiniPro)
        let missing = Set(demo.items.map(\.id)).symmetricDifference(builtIn.items.map(\.id))
        #expect(missing.isEmpty, "\(missing.sorted())")
        #expect(Set(demo.items.map(\.title)).count == demo.items.count)
    }

    @Test func takesEveryAction() {
        let demo = Demo()
        for item in ActionCatalog(profile: demo.state.profile).items { demo.run(item.kind) }
        demo.switcher.stop()
        #expect(demo.state.isReady)
    }

    @Test func switches() {
        let demo = Demo()
        demo.run(.preview(3))
        demo.run(.cut)
        #expect(demo.state.program == 3)
        #expect(demo.state.preview == 1)
        demo.run(.keyOnAir(0, .on))
        #expect(demo.state.keyers[0].isOnAir)
        demo.run(.stream(.on))
        demo.run(.record(.on))
        #expect(demo.state.stream.isActive && demo.state.recording.isActive)
        demo.run(.keyCorner(0, .topLeft))
        #expect(demo.state.keyers[0].positionX < 0 && demo.state.keyers[0].positionY > 0)
        demo.run(.audioMute(demo.state.orderedAudioChannels[0].id))
        #expect(demo.state.orderedAudioChannels[0].mix == .off)
        demo.run(.audioGainStep(demo.state.orderedAudioChannels[1].id, 3))
        #expect(demo.state.orderedAudioChannels[1].faderGain == 300)
    }

    @Test func autoTakesItsTime() async throws {
        let demo = Demo()
        demo.run(.transitionRateStep(-20))
        demo.run(.auto)
        try await Task.sleep(for: .milliseconds(150))
        #expect(demo.state.transition.isRunning)
        #expect(demo.state.program == 1)
        try await Task.sleep(for: .milliseconds(700))
        #expect(!demo.state.transition.isRunning)
        #expect(demo.state.program == 2)
    }

    @Test func recordsAndRunsAMacro() async throws {
        let demo = Demo()
        demo.run(.macroRecord)
        let slot = try #require(demo.state.macroStatus.recordingIndex)
        demo.run(.program(4))
        demo.run(.macroStopRecording)
        demo.run(.program(1))
        #expect(demo.state.macroStatus.recordingIndex == nil)
        #expect(demo.state.macros[slot].isUsed)
        demo.run(.macroRun(slot))
        try await Task.sleep(for: .milliseconds(200))
        #expect(demo.state.program == 4)
    }
}
