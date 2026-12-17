# Switch Board

A Mac app that controls an ATEM Mini Pro over the network, with a keyboard shortcut for any action
and the MultiView in a window.

- **Finds the ATEM by itself.** ATEMs on the network are listed; any other can be reached by typing
  its IP address. Switch Board reconnects on its own after a dropout and when it opens.
- **A shortcut for everything.** Every action the ATEM offers is in Keyboard Shortcuts (⌘K), and
  right-clicking any button sets its key. It starts with 1–8 for Preview, ⇧1–8 for Program, Space for
  Cut and Return for Auto. They can be exported and imported.
- **Works in the background.** Close every window and Switch Board keeps running, in the menu bar and
  the Dock; Settings hides either. Shortcuts with ⌘, ⌃ or ⌥, and function keys, can work while another
  app is in front, and a setting makes plain keys work there with ⌃⌥ held (⌃⌥1 for 1).
- **MultiView window.** Resizable, full screen (⌃⌘F), and able to stay on top. Click a picture for
  Preview, double-click for Program (Settings changes this).
- **Scripts.** AppleScript and shell scripts can run every action and read what the ATEM is doing, so
  Keyboard Maestro and other automation apps can too. See [Scripts](#scripts).
- **A demo, with no ATEM needed.** **Try the Demo** opens a simulated four-input switcher that every button and
  shortcut works on.

Needs macOS 26 or later.

## Live pictures in the MultiView

The ATEM does not send its MultiView over the network, and its USB webcam output and stream carry
only Program. The MultiView leaves the ATEM through HDMI OUT, so live pictures need HDMI OUT
connected to an HDMI capture device plugged into the Mac. Choose the device from the camera menu in
the MultiView window. Without one, Switch Board draws the MultiView from what the ATEM reports:
names, red and green borders, stream and recording status, and the program level. Clicking works the same
either way.

## Scripts

Right-click a button, or an action in Keyboard Shortcuts (⌘K), and choose **Copy AppleScript** or
**Copy Shell Command**. In Keyboard Maestro, paste them into *Execute an AppleScript* or *Execute a
Shell Script*. The first time, macOS asks whether that app may control Switch Board.

```applescript
tell application "Switch Board"
    run action "Preview Camera 2"
    run action "Auto"
    if not recording then run action "Record Start"
end tell
```

```bash
osascript -e 'tell application "Switch Board" to run action "Cut"'
```

- `run action` takes any name in Keyboard Shortcuts, in capitals or not. Names follow the ATEM's own
  names for its inputs, so a script needs changing when an input is renamed. An action's ID, as in an
  exported shortcuts file (`preview.2`), works too and never changes.
- It returns once the ATEM has reported the change, so the next line can rely on it. Auto and Fade to
  Black return when they start, not when they finish.
- It opens Switch Board if need be, and fails with an explanation if no ATEM is connected or there is no
  such action. `osascript` then exits with 1.
- `connected`, `program input`, `preview input`, `streaming` and `recording` can be read, and
  `get action names` lists every action.
- Actions that open a window don't bring it in front of other apps unless the script says `activate` first.

## How it works

- `ATEM/` speaks the ATEM's own protocol (UDP port 9910): the handshake, acknowledgements, resends and
  the message formats. `SwitcherState` holds what the ATEM last reported, and buttons light from that,
  not from what was pressed.
- `Actions/` lists every action once. The panels, the shortcut list and the menus all use that list.
- `Scripting/` has the AppleScript dictionary and what answers it.
- `Shortcuts/` stores keys and handles them; those that work in other apps are system hot keys.
- `App/` has the windows, the menu bar icon and the settings. `DockIcon` decides when the app is in the
  Dock.
- `Demo/` is the simulated switcher: it answers the same commands an ATEM does, inside the app.
- `MultiView/` lays out the windows as the ATEM does and shows the capture device.

ATEM is a trademark of Blackmagic Design, which has no part in this app.

## Building and testing

Open `Switch Board.xcodeproj` in Xcode 27 or later and run. The only dependency is
[Sparkle](https://sparkle-project.org), for updates from `https://beardfm.app/switch-board/appcast.xml`.

- `Tools/atem-simulator.py` is a stand-in ATEM Mini Pro. Run it, then connect to `127.0.0.1`. It prints
  each message it receives, and `--drop 10` loses 10% of packets.
- The tests compare the messages sent with reference messages from
  [atem-connection](https://github.com/Sofie-Automation/sofie-atem-connection).
- In a Debug build, the launch argument `-testPicture YES` stands in for a capture device.
- `Tools/release.sh [--notarize] [--upload]` builds a Developer ID app in a DMG, notarizes it, and
  copies it and its appcast entry into the beardfm.app site checkout. It signs updates with the Sparkle
  key in the login keychain, account `switchboard`. Without that key, installed copies can't be updated,
  so keep a backup.
- `swift Tools/make-icon.swift` redraws the app icon.

### The Mac App Store version

The **Switch Board App Store** target builds the same sources in Apple's sandbox, without Sparkle (the
`APPSTORE` condition). Both versions share a bundle ID and a version number.

- `Tools/archive-appstore.sh` archives it and uploads it to App Store Connect.
- `node Tools/appstore.mjs` sends the listing in `AppStore/metadata.md` and the screenshots, attaches the
  uploaded build and submits it for review. Run it without a command to see what it can do.
- `Tools/make-screenshots.py` composes the screenshots.

The first two need `ASC_KEY_ID` and `ASC_ISSUER_ID` in the environment, which name an App Store Connect API key.
