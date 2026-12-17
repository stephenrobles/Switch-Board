import AppKit

// AppleScript, and so `osascript` in a shell script. SwitchBoard.sdef describes the commands and
// properties to scripts and names the classes and keys here.

/// `run action "Cut"`. The reply waits for the ATEM, without holding up the app.
@objc(RunActionCommand)
final class RunActionCommand: NSScriptCommand {
    override func performDefaultImplementation() -> Any? {
        let name = directParameter as? String ?? ""
        suspendExecution()
        Task {
            do throws(ScriptProblem) {
                try await AppDelegate.model.runFromScript(name)
            } catch {
                scriptErrorNumber = error.number
                scriptErrorString = error.message
            }
            resumeExecution(withResult: nil)
        }
        return nil
    }
}

/// What a script is told when its action didn't run.
enum ScriptProblem: Error, Equatable {
    case unknownAction(String)
    case notConnected(title: String)

    var number: Int {
        switch self {
        case .unknownAction: errAENoSuchObject
        case .notConnected: errAEEventFailed
        }
    }

    var message: String {
        switch self {
        case .unknownAction(let name): "Switch Board has no action called “\(name)”. They are all listed in Keyboard Shortcuts (⌘K)."
        case .notConnected(let title): "Switch Board isn’t connected to an ATEM, so “\(title)” was not sent."
        }
    }
}

/// The properties of `application "Switch Board"`.
extension NSApplication {
    private var model: AppModel { AppDelegate.model }

    @objc var scriptIsConnected: Bool { model.isReady }
    @objc var scriptProgramInput: String { model.isReady ? model.state.source(model.state.program).name : "" }
    @objc var scriptPreviewInput: String { model.isReady ? model.state.source(model.state.preview).name : "" }
    @objc var scriptIsStreaming: Bool { model.isReady && model.state.stream.isActive }
    @objc var scriptIsRecording: Bool { model.isReady && model.state.recording.isActive }
    @objc var scriptActionNames: [String] { model.catalog.items.map(model.catalog.scriptName) }
}

/// A script that runs one action, ready to paste.
nonisolated enum ActionScript {
    static func appleScript(_ name: String) -> String {
        let escaped = name.replacing("\\", with: "\\\\").replacing("\"", with: "\\\"")
        return "tell application \"Switch Board\" to run action \"\(escaped)\""
    }

    static func shellCommand(_ name: String) -> String {
        "osascript -e '\(appleScript(name).replacing("'", with: "'\\''"))'"
    }
}
