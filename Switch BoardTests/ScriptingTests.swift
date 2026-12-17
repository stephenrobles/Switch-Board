import AppKit
import Testing
@testable import Switch_Board

struct ScriptingTests {
    private func connectedToDemo() async -> AppModel {
        let model = AppModel()
        model.connect(to: .demo)
        return model
    }

    /// The first action waits for the connection that opening the app starts.
    @Test func runsActionsByNameOrID() async throws {
        let model = await connectedToDemo()
        try await model.runFromScript("Cut")
        let camera = model.state.source(3).name
        try await model.runFromScript("Preview \(camera)")
        #expect(model.isReady)
        #expect(model.state.preview == 3)
        try await model.runFromScript("cut")
        #expect(model.state.program == 3)
        try await model.runFromScript("program.2")
        #expect(model.state.program == 2)
        model.disconnect()
    }

    /// Each of these starts from what the ATEM last reported, so each has to wait for the one before.
    @Test func everyActionSeesTheResultOfTheLast() async throws {
        let model = await connectedToDemo()
        try await model.runFromScript("Cut")
        let channel = try #require(model.state.orderedAudioChannels.first)
        for _ in 1...3 { try await model.runFromScript("\(model.state.audioName(channel.id)) Down 1 dB") }
        #expect(model.state.orderedAudioChannels.first?.faderGain == channel.faderGain - 300)
        let onAir = model.state.keyers[0].isOnAir
        try await model.runFromScript("Key On/Off")
        #expect(model.state.keyers[0].isOnAir != onAir)
        try await model.runFromScript("Key On/Off")
        #expect(model.state.keyers[0].isOnAir == onAir)
        model.disconnect()
    }

    @Test func explainsWhatWentWrong() async {
        let model = AppModel()
        await #expect(throws: ScriptProblem.notConnected(title: "Cut")) { try await model.runFromScript("Cut") }
        model.connect(to: .demo)
        await #expect(throws: ScriptProblem.unknownAction("Explode")) { try await model.runFromScript("Explode") }
        model.disconnect()
    }

    @Test func everyScriptNameLeadsBackToItsAction() {
        var profile = SwitcherProfile.atemMiniPro
        // Two cameras with the same name.
        profile.sources[1].name = profile.sources[0].name
        for catalog in [ActionCatalog(profile: .atemMiniPro), ActionCatalog(profile: profile)] {
            for item in catalog.items { #expect(catalog.item(named: catalog.scriptName(item))?.id == item.id) }
        }
        #expect(ActionCatalog(profile: profile).scriptName(ActionCatalog(profile: profile)["preview.2"]!) == "preview.2")
    }

    @Test func copiedScriptsSurviveQuotes() throws {
        #expect(ActionScript.appleScript("Cut") == #"tell application "Switch Board" to run action "Cut""#)
        #expect(ActionScript.shellCommand("Cut") == #"osascript -e 'tell application "Switch Board" to run action "Cut"'"#)

        let name = #"Preview "Mum's" C:\Cam"#
        // Has a shell print what osascript would be given.
        let shell = Process(), output = Pipe()
        shell.executableURL = URL(filePath: "/bin/sh")
        shell.arguments = ["-c", ActionScript.shellCommand(name).replacing("osascript -e", with: "printf %s")]
        shell.standardOutput = output
        try shell.run()
        let script = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        #expect(script == ActionScript.appleScript(name))
        // And AppleScript read the name back.
        let literal = script.replacing("tell application \"Switch Board\" to run action ", with: "return ")
        #expect(NSAppleScript(source: literal)?.executeAndReturnError(nil).stringValue == name)
    }

    /// A name in the sdef that the app doesn't answer to would fail only once a script used it.
    @Test func dictionaryMatchesTheApp() throws {
        #expect(NSClassFromString("RunActionCommand") is NSScriptCommand.Type)
        let url = try #require(Bundle.main.url(forResource: "SwitchBoard", withExtension: "sdef"))
        let sdef = try XMLDocument(contentsOf: url)
        let keys = try sdef.nodes(forXPath: "//property/cocoa/@key").compactMap(\.stringValue)
        #expect(keys.count == 7)
        for key in keys { #expect(NSApp.value(forKey: key) != nil) }
    }
}
