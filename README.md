# TransPop

A small macOS menu bar app: select text in any app, press **⌥D**, and a popup next to the selection shows the translation.

- Popup shows the translation only; for a single word, a **Dictionary** button expands it into a dictionary view (phonetics, pronunciation, other translations, definitions).
- Two translation engines, **Google** (default) and **Apple** (Translation framework), with automatic fallback to the other one when the first fails.
- Translate from any of 33 languages (or detect the language) into any of them, with an optional reverse direction.
- No third-party dependencies: Apple frameworks only.

<p align="center">
  <img src="docs/images/dictionary-scene.png" width="720" alt="The word “take” is selected in a document window; the TransPop popup right under it shows the Vietnamese translation “lấy” with the dictionary expanded: phonetics, speaker button, other translations and definitions">
  <br><sub>Select a word, press ⌥D: translation and dictionary right under the selection</sub>
</p>

<p align="center">
  <img src="docs/images/settings.png" width="420" alt="TransPop Settings window: shortcut, Translate from and into, reverse direction, translation and dictionary engines, fallback, launch at login, Accessibility status">
  <br><sub>Settings</sub>
</p>

## Download

**[Download TransPop.dmg](https://github.com/huylaez/trans-pop/releases/latest/download/TransPop.dmg)** from the [latest release](https://github.com/huylaez/trans-pop/releases/latest). Universal app (Apple silicon and Intel), macOS 26 or later.

1. Open `TransPop.dmg` and drag **TransPop** onto **Applications**.
2. Open TransPop from Applications. The app is signed ad hoc and isn't notarized, so the first time macOS blocks it: go to System Settings → Privacy & Security and click **Open Anyway** (or run `xattr -d com.apple.quarantine /Applications/TransPop.app`).
3. Click the speech-bubble icon in the menu bar → **Grant Accessibility access…** and enable TransPop.
4. Select text anywhere and press **⌥D**.

## Requirements

- macOS 26 or later (tested on macOS 27)
- Xcode 27 to build from source
- Accessibility permission (to read the selected text in other apps)

## Build and run

```bash
git clone git@github.com:huylaez/trans-pop.git
cd trans-pop
open TransPop.xcodeproj
```

Run the **TransPop** scheme. The app has no Dock icon; look for the speech-bubble icon in the menu bar.

From the command line:

```bash
xcodebuild -project TransPop.xcodeproj -scheme TransPop -configuration Debug -derivedDataPath build/DerivedData build
open build/DerivedData/Build/Products/Debug/TransPop.app
```

### Package a release

```bash
scripts/make-dmg.sh   # builds Release and writes build/TransPop.dmg
```

The packaged app is always signed ad hoc, so no developer Apple ID or team ID ends up in a published build; the script refuses to package an app that carries one.

### Install for everyday use

Build the Release configuration and copy it to Applications (Release builds print and log nothing):

```bash
xcodebuild -project TransPop.xcodeproj -scheme TransPop -configuration Release -derivedDataPath build/DerivedData build
ditto build/DerivedData/Build/Products/Release/TransPop.app /Applications/TransPop.app
open /Applications/TransPop.app
```

Then turn on **Launch at login** in Settings.

### Code signing

The project builds out of the box with ad-hoc signing. With ad-hoc signing macOS treats every rebuild as a new app, so the Accessibility permission has to be granted again after each build. To avoid that, sign with your own Apple Development certificate:

```bash
cp Config/Signing.local.xcconfig.example Config/Signing.local.xcconfig
```

Then set `DEVELOPMENT_TEAM` in `Config/Signing.local.xcconfig` to your team ID (Xcode → Settings → Accounts). That file is git-ignored; no team ID is committed.

### Accessibility permission

On first use, choose **Grant Accessibility access…** in the menu bar menu (or **Open System Settings** in the popup) and enable TransPop in System Settings → Privacy & Security → Accessibility.

## Usage

| Action | How |
|---|---|
| Translate the selection | Select text, press **⌥D** (or menu → Translate selection) |
| Dictionary for a word | Click **Dictionary** in the popup, or press ⌥D again while it is open |
| Hear the pronunciation | Speaker button in the dictionary view |
| Copy the translation | ⌘C in the popup (copies the selection inside it, or everything) |
| Close the popup | Esc, or click anywhere else |
| Settings | Menu → Settings… (⌘,) |

Settings: shortcut, Translate from / into (searchable), reverse direction, translation engine, dictionary engine, fallback, launch at login.

## How it works

1. **Hotkey**: Carbon `RegisterEventHotKey`.
2. **Selected text**, in this order:
   1. Accessibility (`AXSelectedText`, or the text-marker range in web views): no clipboard involved.
   2. Pressing the app's own **Edit → Copy** menu item through Accessibility.
   3. A synthesized ⌘C.

   Steps 2 and 3 back up the clipboard first and restore it afterwards when it is safe to do so.
3. **Translation** through `TranslationService`: picks the direction (From / Into / Reverse), the engine, falls back to the other engine on failure, adds Google dictionary data for single words, splits long text into pieces, and caches the last 50 results in memory.
4. **Popup**: a non-activating floating panel placed under the selection when the app reports its position, otherwise next to the pointer.

The full design, decisions and measurements are in [DESIGN.md](DESIGN.md).

### Engines and privacy

- **Google** uses the unofficial `translate.google.com/translate_a/single?client=gtx` endpoint (no API key). It can rate-limit or change without notice; personal use only. The selected text is sent to Google.
- **Apple** uses the Translation framework with the language models macOS reports as installed. The models run on the Mac, so with them installed the text doesn't leave it.
- Dictionary data (single words) always comes from Google.
- Pronunciation uses Google's voice (the word is sent to Google); without a connection it falls back to the macOS system voice, offline.

## Project layout

```
TransPop/
  App/          app delegate, menu bar item, Accessibility permission
  Trigger/      global hotkey and shortcut model
  TextGrab/     reading the selection, clipboard backup/restore, text cleanup
  Translate/    engines, direction rules, language detection, chunking, cache
  Popup/        popup panel, placement, dictionary view, speech
  Settings/     settings model, Settings window, language picker, shortcut recorder
TransPopTests/  unit tests (Swift Testing)
Config/         signing settings
DESIGN.md       design document
```

## Tests

```bash
xcodebuild -project TransPop.xcodeproj -scheme TransPop -derivedDataPath build/DerivedData test
```

README screenshots: `swift scripts/compose-readme-scene.swift <popup.png> docs/images/dictionary-scene.png`, with the popup snapshot from `--selftest-popup take --expanded --snapshot <popup.png>`.

Debug builds also accept launch arguments for checks without selecting text, e.g. `--selftest-service "<text>"`, `--selftest-popup <word> --expanded --snapshot <png>`, `--selftest-settings --snapshot <png>`.

## Known limitations

- Chromium browsers and Electron apps don't report the selection's position, so the popup appears next to the pointer there. Getting the position would need switches that make those apps keep a full accessibility tree in memory, which TransPop deliberately doesn't set.
- Apps that copy on selection (some terminals) overwrite the clipboard before the hotkey is pressed; TransPop restores the clipboard as it was at hotkey time.
- Requests to the Google endpoint use TLS 1.2: from an app bundle over TLS 1.3 they get HTTP 429.

## License

[GPL-3.0](LICENSE)
