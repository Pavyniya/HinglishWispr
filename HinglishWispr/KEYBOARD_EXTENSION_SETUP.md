# HinglishWispr Keyboard Extension Setup

This repo now includes a scaffold for a custom keyboard extension so you can dictate Hinglish anywhere.

What’s included
- HinglishWisprKeyboard/KeyboardViewController.swift
- HinglishWisprKeyboard/ExtensionSpeechCoordinator.swift
- HinglishWisprKeyboard/ExtensionShared.swift (App Group preferences helper)
- HinglishWisprKeyboard/Info.plist.template (use as the extension’s Info.plist)

One-time Xcode steps
1) Add the extension target
   - File > New > Target… > iOS > Custom Keyboard Extension
   - Product Name: HinglishWisprKeyboard
   - Language: Swift, Include UI: checked
   - Finish

2) Add the scaffold files to the extension target
   - Drag the files from HinglishWispr/HinglishWisprKeyboard into the new target folder in Xcode (choose “Add to targets: HinglishWisprKeyboard”).
   - Replace the template KeyboardViewController with ours.
   - Set Info.plist for the extension from Info.plist.template (or copy its NSExtension block).

3) Signing & App Group
   - App target and Extension target > Signing & Capabilities:
     - Set Team
     - Add App Groups capability, create e.g. group.com.yourname.hinglishwispr
   - In the app’s Info.plist (or Config.plist that is exported into Info), add key:
     - AppGroupIdentifier = group.com.yourname.hinglishwispr

4) Embed the extension
   - App target > Build Phases > Embed App Extensions:
     - Ensure HinglishWisprKeyboard.appex is listed. If not, add a “Copy Files Phase” with Destination: Embed App Extensions.

5) RequestsOpenAccess (to enable cloud providers)
   - Extension Info.plist must contain:
     - NSExtension > NSExtensionAttributes > RequestsOpenAccess = YES

Build & install
- Select your iPhone as the run destination.
- Select the app scheme (HinglishWispr) and press Run to install app + extension.

Enable keyboard on iPhone
- Settings > General > Keyboard > Keyboards > Add New Keyboard… > Third‑Party Keyboards > HinglishWisprKeyboard.
- Tap the entry and turn ON “Allow Full Access” for network recognition.

Use it
- In any app’s text field, long‑press the globe key and pick “HinglishWisprKeyboard”.
- Tap mic to dictate. Romanized Hinglish shows in preview; tap Insert to commit.

Change settings inside the keyboard
- Tap the gear icon:
  - Language (Hi/Pa/Gu/Mr)
  - Provider (Apple/Google/Reverie) – Apple is not used in extension; prefer Google/Reverie with Full Access.
  - Romanize toggle
- Settings persist via App Group so the host app can share them.

Troubleshooting
- If the keyboard doesn’t appear, uninstall app and reinstall via Xcode.
- Confirm extension is embedded and deployment target matches device iOS.
- Ensure Developer Mode is enabled on device (iOS 16+).
- If network calls fail, check “Allow Full Access” is ON.
