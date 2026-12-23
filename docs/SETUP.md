# Set up Recorte

[User guide](README.md) · [Shortcuts](SHORTCUTS.md) · [Troubleshooting](TROUBLESHOOTING.md)

## Install with a local package

The experimental installer targets macOS 14 or later. Build it on the target Mac with the tools listed [below](#build-and-run). Run `zsh scripts/package.sh` from the repository root. The package name ends in `arm64` for Apple silicon or `x86_64` for Intel.

1. Save open edits, stop recording and quit Recorte. Quitting clears session history.
2. Open the matching `.pkg` in `Artifacts/Installer/`. Choose **Continue**, review the destination and choose **Install**. macOS may request administrator authorization.
3. Open **/Applications/Recorte.app**. Look for the viewfinder in the menu bar. Press **⌃⌥4** to test a small capture. Check [screen recording access](#permissions-and-optional-tools) if needed.
4. If you previously ran a copy elsewhere, update your [MCP command](AI.md#connect-an-mcp-client) to `/Applications/Recorte.app/Contents/MacOS/Recorte` with the argument `--mcp`.

For automatic startup, turn on **Settings → General → Open Recorte at login** in the installed copy. To use **⇧⌘3**, **⇧⌘4** and **⇧⌘5**, enable [macOS screenshot shortcuts](SETTINGS.md#shortcuts).

Updates target the copy in `/Applications`. Copies in a checkout or in `~/Applications` remain separate. Camera access, microphone access and FFmpeg setup are separate choices.

**Upgrading from a browser extension build** — If you connected a browser, use **Settings → Browser → Disconnect** in the older app before upgrading. Remove the unpacked Recorte extension in the browser. Version 0.32.0 ships without the extension or host and leaves browser profiles untouched. If you upgraded first, the obsolete registration file is named `NativeMessagingHosts/studio.recorte.capture.json` under the browser’s Application Support folder. Check that it points to the old Recorte helper before removing it.

The installer is unsigned and has not been notarized. macOS may block downloaded test builds. Build from the reviewed source locally. [Package checks](DEVELOPMENT.md#verify-the-installer) cover the archive contents and checksum.

## Build and run

Use a Mac running macOS 14 or later. Install Xcode or the Command Line Tools with a Swift 6 toolchain. Run `swift --version` to check it. From an existing checkout, skip the first two commands.

```sh
git clone https://github.com/halan/recorte.git
cd recorte
./dev run
```

The script builds the app and signs it locally. It writes **Recorte.app** into the repository root. For local permission checks, keep this copy in the primary checkout and quit it before rebuilding. Run `./dev identity` to compare running paths and signatures. Decide where to keep it before configuring [MCP](AI.md), which refers to that location.

Local builds use ad hoc signing by default. If you have a valid Apple Development identity, set `RECORTE_SIGN_IDENTITY` to that identity when running `zsh ./build.sh`. Use the same identity for subsequent builds. [Apple explains how code signing requirements identify updates](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements).

When upgrading from an earlier bundle name, update any absolute MCP paths. Your existing projects and preferences carry over. New recordings default to `~/Movies/Recorte` unless you chose a custom folder. Older recordings stay in their original folder.

After rebuilding, save work in open editors, stop any recordings and quit the running copy before reopening. Quitting clears session history. Check the version in the Settings sidebar.

## Find your way around

| Menu bar | Settings |
| :---: | :---: |
| ![Commands and default shortcuts in the Recorte launcher](screenshots/menu.png) | ![General settings with separate screenshot and recording columns](screenshots/settings-general.png) |

Open the viewfinder menu and choose **Preferences…**. In a Recorte document window, **⌘,** also opens settings. The sidebar remembers your last page. This guide uses **Settings** for that window.

## Permissions and optional tools

Recorte checks screen recording access even if you have already captured an image in this session. If access is missing, Recorte cancels the current attempt and shows **Recorte permissions** first. Each row explains why the feature needs access. **Allowed** means access is already available.

For **Capture Area**, System Settings opens automatically after a short pause. You can choose **Allow** to open it immediately, or **Close** or **Esc** to cancel. The Screen Recording row moves from the summary to the first app list. With VoiceOver enabled, or if the summary loses focus before opening Settings, choose **Allow** when ready.

| Before Settings opens | While the guide is in Settings |
| --- | --- |
| ![Screen Recording summary announcing that System Settings will open automatically](screenshots/permission-screen-request.png) | ![A dashed placeholder in the summary while the Screen Recording row is in Settings](screenshots/permission-screen-pending.png) |

For automatic scrolling, open **Recorte Settings → Capture → Capture → Accessibility** and choose **Allow**. In the permission summary, choose **Allow** beside the missing permission. After granting access, return to the page. If you opened the guide from **Auto**, click **Auto** again. If you started from a suggested viewport, start Scrolling Capture again.

![Recorte permissions for automatic scrolling with Screen Recording allowed and Accessibility waiting for Allow](screenshots/permission-report.png)

For recordings, allow the camera and microphone inputs you selected. macOS can show a native prompt after **Allow**. If you previously denied an input, enable it in System Settings. The same selection returns after approval. Check the live preview and choose a recording card when ready.

![Camera and microphone permission requests while the recording selection is preserved](screenshots/permission-recording.png)

### If Recorte is missing from the list

1. Start a capture or choose **Enable screen recording for Recorte** from the warning triangle in the menu bar. For automatic scrolling, use **Auto** in the capture bar or **Accessibility** in [Capture settings](SETTINGS.md#capture-and-files).
2. Wait for the guide to appear. For **Accessibility**, choose **Allow**. The Accessibility card appears below the Settings window. If space is tight, a compact card sits on the left and its arrow points right. With Reduce Motion enabled the card and arrow appear in place. For Screen Recording, use the **first** list, above **System Audio Recording Only**. If Accessibility is available, the guide follows the bottom of the first list. Otherwise, Recorte estimates its position from the window height. You can move the guide by its background if your list is shorter or longer.
3. Drag the Recorte icon or name from the [floating guide](screenshots/permission-screen.png) into the list. The item represents the running app. If Recorte is already listed, turn it on. Confirm any prompts from macOS.
4. If the list rejects a drop or you prefer the keyboard, choose **Copy app path**. Click **+** below the list, press **⇧⌘G**, paste the path and confirm **Recorte.app**. Move the card by its background if a control is covered.
5. Use the round left arrow or **Esc** with the card focused to return to the report. When Recorte detects all required permissions the guide closes. Reopen the same app if macOS asks. Choose **Capture Area** again from the menu bar.

![The selected permission leaves a dashed space in the report while System Settings is open](screenshots/permission-pending.png)
![Example with eight sample apps. Even at the top of the jump, the arrow leaves the plus and minus buttons visible.](screenshots/permission-placement.png)
![Accessibility guide below Settings with the arrow pointing up](screenshots/permission-below.png)

![Compact Accessibility guide beside the list with the arrow pointing right](screenshots/permission-accessibility.png)

### After a local rebuild

If Recorte is missing, drag it normally. If its switch is off, turn it on. If it is already on and the same app still lacks screen access after a relaunch, select **Recorte** in the first list and click **−**. Then drag Recorte from the guide to that list and follow the macOS prompts.

The guide compares the running code with the signing requirement saved locally after the last successful screen access check. A mismatch can explain a stale entry. On a local ad hoc build without that history, the guide gives conditional advice. Recorte cannot tell which signature is attached to an entry in Settings and never removes an entry automatically.

During recovery, if Accessibility is already allowed, Recorte checks the first list in the foreground Settings window for its own name. It keeps no other app names. When the row disappears and the shorter list is stable, the guide advances to the drag step. Keep the first list and its **+** and **−** buttons visible. If the list is unreadable or the guide stays on step 1, choose **Next**. Use **Back** beside the instruction to review step 1. The icon remains draggable throughout. No extra permission is needed.

![Step 1 of 2 with instructions to remove an enabled but stale Recorte entry using the minus button](screenshots/permission-signature.png)
![Step 2 of 2 with the running Recorte app ready to drag into the first list](screenshots/permission-readd.png)

| You want to | What you need | How to check |
| --- | --- | --- |
| Edit an existing image | An image file or clipboard image | Under **Screenshot Editor**, choose **Open…** or **Open from Clipboard**. |
| Capture another app, measure, scroll or record | Screen recording access for the running copy of Recorte | Open **System Settings → Privacy & Security**, find the screen recording controls, allow Recorte and reopen it. Try a small selection. |
| Scroll automatically | Accessibility access to post scroll events | Use **Settings → Capture → Accessibility** or click **Auto**. The toolbar pauses sampling during setup. Return to the original page before choosing **Auto** or **Resume**. |
| Add a camera overlay | Camera access | Enable the camera for a region or display, or record from Video Editor. [Camera overlay](VIDEO.md#camera-overlay) |
| Narrate a recording | Microphone access when you enable microphone input | Turn on the microphone, approve access and choose a recording card. Leave it off for a silent demonstration. |
| Record computer audio or isolate a moving window | macOS 15 or later | Check the input controls in [Record Screen](VIDEO.md). |
| Export a Video Editor movie or record a GIF | A local FFmpeg executable | Check either path below. Basic screen recording uses the system recorder. |
| [Select a panel](CAPTURE.md#smart-selection) | Screen Recording | Optional Accessibility access adds control bounds. Manual selection works without it. |
| Share by token | A local MCP client with stdio and image support | Follow the [MCP setup](AI.md#connect-an-mcp-client). Plain image copy works independently. |

Recorte checks `/opt/homebrew/bin/ffmpeg` and `/usr/local/bin/ffmpeg`. With Homebrew installed, run `brew install ffmpeg` if needed. To check the paths Recorte uses, run the following in Terminal.

```sh
for ffmpeg in /opt/homebrew/bin/ffmpeg /usr/local/bin/ffmpeg; do
  if test -x "$ffmpeg"; then "$ffmpeg" -version | head -1; fi
done
```

## Choose a language

Recorte supports English, Brazilian Portuguese, Spanish, French, German, Japanese and Simplified Chinese. English is the fallback.

To choose a language for the app, open **System Settings → General → Language & Region → Applications**, add Recorte, select a language and relaunch the app. Changing the interface language does not change the languages used for privacy scanning or name detection.

## Reopen a window

Recorte starts in the menu bar. Opening the editor, Video Editor, Send to AI, Collection or another working window adds the app to the Dock. Use **⌘M** or the yellow button to minimize. Click the Dock icon to restore a minimized window or bring the last active one forward. Right-click the icon to choose a specific window. Closing the last working window returns Recorte to the menu bar. Pins, capture overlays and floating previews stay independent.

Use **About Recorte…** to inspect the running app. **Quit** closes the session. Stop an active recording first and save any edits you want to keep.

---

[All guides](README.md) · [Take a screenshot →](CAPTURE.md)
