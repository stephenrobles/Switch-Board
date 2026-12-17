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

## How it works

- `ATEM/` speaks the ATEM's own protocol (UDP port 9910): the handshake, acknowledgements, resends and
  the message formats. `SwitcherState` holds what the ATEM last reported, and buttons light from that,
  not from what was pressed.
- `Actions/` lists every action once. The panels, the shortcut list and the menus all use that list.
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
