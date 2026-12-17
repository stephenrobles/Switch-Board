# Switch Board — App Store listing

Everything entered in App Store Connect, kept here as the source of truth. Uploaded by
`Tools/appstore.mjs` (metadata, screenshots, build attachment, submission).

ATEM and Blackmagic Design stay out of the name, subtitle, keywords, promotional text and screenshots:
they are another company's trademarks. The description uses them only to say what the app works with.

## App Information

- **Name:** Switch Board: Live Switcher
- **Subtitle (30):** Switch cameras by keyboard
- **Bundle ID:** fm.beard.SwitchBoard (Mac)
- **SKU:** SwitchBoard
- **Primary category:** Photo & Video
- **Secondary category:** Utilities
- **Content rights:** Does not contain, show, or access third-party content
- **Age rating:** 4+ (no questionnaire items apply)
- **Price:** Free, all territories except mainland China (Apple asks new apps there for a Chinese security
  assessment report)
- **Copyright:** 2026 Stephen Robles
- **Privacy Policy URL:** https://beard.fm/app/switch-board/privacy/
- **Support URL:** https://beard.fm/app/support/?app=switch-board
- **Marketing URL:** https://beard.fm/app/switch-board/
- **App privacy:** Data Not Collected

## Version Information

**Promotional text (170):**
Run your live video switcher from the keyboard, even while another app is in front. No switcher yet? Try every button and shortcut in the demo. Free and open source.

**Description (4000):**
Switch Board controls an ATEM Mini Pro video switcher over your network. Give any action a keyboard shortcut, and switch from a MultiView window that goes as big as your screen.

No switcher nearby? Click Try the Demo and use every button and shortcut on a simulated one.

A SHORTCUT FOR ANY ACTION
• Right-click a button and press a key
• To begin with, 1 to 4 preview your cameras, Shift and a number puts one on Program, Space cuts and Return runs the transition
• See and change every shortcut in one list, and export them to another Mac

SWITCH FROM ANY APP
• Close every window and keep switching: Switch Board stays in the menu bar
• Let shortcuts work while your notes or slides are in front
• Hide the menu bar icon, the Dock icon or both

ADD IT TO YOUR AUTOMATIONS
• Run any action from AppleScript, a shell script or any automation app that can run one
• Right-click a button to copy the script for it, ready to paste
• Scripts can also read what is on Program and Preview, and whether you are connected, streaming or recording

EVERY BUTTON IN REACH
• Program, Preview and transitions are always in view
• Keys, picture in picture, audio, media, macros, outputs and cameras are in tabs underneath
• Start and stop the stream or the recording, and see how long each has been running
• Buttons show what the switcher reports, so they stay right when someone presses one on the switcher itself

MULTIVIEW IN A WINDOW
• Resize it, keep it on top of your other windows, or make it full screen
• Click a picture to preview it, double-click to put it on Program
• With just the network, it shows the name of each input, red and green borders, stream and recording times, and the audio level
• For live pictures, connect the switcher's HDMI output to an HDMI capture device plugged into your Mac. The switcher doesn't send its MultiView over the network

FINDS YOUR SWITCHER
• Switchers on your network are listed when you open the app, or you can type an IP address
• Switch Board remembers the one you used and reconnects if the network drops

PRIVATE
• No account, no analytics and no tracking. Switch Board talks only to your switcher, on your own network

WHAT YOU NEED
Switch Board is made for the ATEM Mini Pro, connected by Ethernet to the same network as your Mac. Other ATEM switchers may connect, but some controls could be missing or not work. Requires macOS 26 or later.

Switch Board is free and open source under the MIT license.

ATEM is a trademark of Blackmagic Design. Switch Board is an independent app. It is not made, endorsed or supported by Blackmagic Design.

**Keywords (100):**
video,streaming,broadcast,multiview,hotkeys,production,macro,transition,recording,podcast,mixer

**What's New:**
The first version on the App Store.

## App Review Information

- **Sign-in required:** No
- **Contact:** Stephen Robles (`Tools/appstore.mjs` reuses the phone and email on file for his other apps; they are not kept here)
- **Notes:**
  NO HARDWARE IS NEEDED TO REVIEW THIS APP. Open Switch Board and click "Try the Demo" in its window. A
  simulated four-camera switcher opens and every control works on it.
  Things to try in the demo: click a source under Program or Preview; press 1 to 4 to choose the Preview
  source, Space to cut and Return to run the transition; choose View > MultiView and click or double-click a
  picture; right-click any button to set its keyboard shortcut, or choose View > Keyboard Shortcuts.
  File > Disconnect leaves the demo.
  What the app does: it is a remote control for a hardware video switcher that the user owns, the ATEM Mini
  Pro, and talks to it directly over the local network. The name ATEM is used only to say which hardware the
  app works with. The app is independent and contains no artwork, logos or code from the hardware's maker.
  Local network: used to find the switcher (Bonjour) and to control it. The demo does not need it.
  Camera: asked for only if the user chooses an HDMI capture device in the MultiView window's camera menu,
  to show that device's live picture. Nothing is recorded or sent anywhere. The demo does not need it.
  Menu bar: the app keeps running in the menu bar and the Dock after its windows are closed, so that its
  keyboard shortcuts keep working. Settings hides either icon. Quit is in both menus.
  AppleScript: other apps can run the app's own actions and read its state (SwitchBoard.sdef has one command
  and a few read-only properties). The app itself sends no Apple events and controls no other app. To try it,
  right-click any button in the demo, choose Copy AppleScript, and run it in Script Editor.
  The app makes no internet connections and collects no data.

## Screenshots

Mac (2880 × 1800), in `AppStore/screenshots/`, all taken in the demo. `Tools/make-screenshots.py` composes them:
- `mac-01-multiview.png` — the MultiView window
- `mac-02-controls.png` — the controls
- `mac-03-shortcuts.png` — Keyboard Shortcuts
- `mac-04-audio.png` — audio, with the stream and recording running
